// SPDX-License-Identifier: GPL-3.0-or-later
#include "localdrop.h"

#include <QClipboard>
#include <QCryptographicHash>
#include <QDir>
#include <QDirIterator>
#include <QFile>
#include <QFileInfo>
#include <QGuiApplication>
#include <QHostInfo>
#include <QJsonArray>
#include <QJsonDocument>
#include <QMimeDatabase>
#include <QNetworkAccessManager>
#include <QNetworkDatagram>
#include <QNetworkInterface>
#include <QNetworkReply>
#include <QProcess>
#include <QRandomGenerator>
#include <QSaveFile>
#include <QSslCertificate>
#include <QSslKey>
#include <QStandardPaths>
#include <QUdpSocket>
#include <QUrlQuery>
#include <QUuid>

#include <cmath>
#include <unistd.h>

namespace
{
const QHostAddress kGroup(QStringLiteral("224.0.0.167"));
constexpr quint16 kPort = 53317;      // LocalSend's
constexpr quint16 kWebPort = 53318;   // Share via Link (plain HTTP, for browsers)
constexpr int kVisibleMinutes = 10;
const auto kApi = QStringLiteral("/api/localsend/v2/");

QString upperHash(const QSslCertificate &c)
{
    return QString::fromLatin1(c.digest(QCryptographicHash::Sha256).toHex()).toUpper();
}

QByteArray json(const QJsonObject &o) { return QJsonDocument(o).toJson(QJsonDocument::Compact); }

// A received file's name made safe: folders kept, nothing climbing out.
QString safeRelative(QString name)
{
    name.replace(QLatin1Char('\\'), QLatin1Char('/'));
    QStringList parts;
    for (const QString &p : name.split(QLatin1Char('/'), Qt::SkipEmptyParts))
        if (p != QLatin1String(".") && p != QLatin1String("..")) parts << p;
    return parts.isEmpty() ? QStringLiteral("file") : parts.join(QLatin1Char('/'));
}

// "name.ext", "name (1).ext", "name (2).ext"... whichever is free.
QString freePath(const QString &path, const QSet<QString> &taken)
{
    if (!QFileInfo::exists(path) && !taken.contains(path)) return path;
    const QFileInfo fi(path);
    const QString base = fi.completeBaseName(), suffix = fi.suffix().isEmpty() ? QString() : QLatin1Char('.') + fi.suffix();
    for (int i = 1;; ++i) {
        const QString p = fi.dir().filePath(QStringLiteral("%1 (%2)%3").arg(base).arg(i).arg(suffix));
        if (!QFileInfo::exists(p) && !taken.contains(p)) return p;
    }
}

QString lanAddress()
{
    for (const QNetworkInterface &iface : QNetworkInterface::allInterfaces()) {
        if (!(iface.flags() & QNetworkInterface::IsUp) || (iface.flags() & QNetworkInterface::IsLoopBack)) continue;
        for (const QNetworkAddressEntry &e : iface.addressEntries())
            if (e.ip().protocol() == QAbstractSocket::IPv4Protocol && !e.ip().isLoopback()) return e.ip().toString();
    }
    return QStringLiteral("127.0.0.1");
}
} // namespace

LocalDrop::LocalDrop(QSettings *settings, QObject *parent)
    : QObject(parent)
    , m_settings(settings)
    , m_net(new QNetworkAccessManager(this))
{
    m_mode = m_settings->value(QStringLiteral("LocalDrop/Mode"), QStringLiteral("everyone")).toString();
    m_until = m_settings->value(QStringLiteral("LocalDrop/Until")).toDateTime();
    m_favorites = QJsonDocument::fromJson(m_settings->value(QStringLiteral("LocalDrop/Favorites")).toByteArray()).array().toVariantList();
    QFile h(dataDir() + QStringLiteral("/history.json"));
    if (h.open(QIODevice::ReadOnly)) m_history = QJsonDocument::fromJson(h.readAll()).array().toVariantList();
    loadIdentity();

    m_scanTimer.setInterval(8000);
    connect(&m_scanTimer, &QTimer::timeout, this, [this] { prune(); scan(); });
    m_expiry.setSingleShot(true);
    connect(&m_expiry, &QTimer::timeout, this, &LocalDrop::expire);
    // Progress arrives often: tell QML at most ten times a second.
    m_emitTimer.setSingleShot(true);
    m_emitTimer.setInterval(100);
    connect(&m_emitTimer, &QTimer::timeout, this, &LocalDrop::devicesChanged);
    m_progressTimer.setInterval(150);
    connect(&m_progressTimer, &QTimer::timeout, this, &LocalDrop::checkReceived);
    // Say hello now and then while discoverable, as LocalSend does.
    m_announceTimer.setInterval(60000);
    connect(&m_announceTimer, &QTimer::timeout, this, &LocalDrop::announce);

    m_server.bodySink = [this](const LdRequest &r) { return sink(r); };
    m_server.handler = [this](const LdRequest &r, LdReply reply) { handle(r, reply); };
    m_server.sinkAborted = [this](QIODevice *device) {
        for (InFile &f : m_in.files)
            if (f.file == device) { f.file->remove(); f.file->deleteLater(); f.file = nullptr; }
    };
    m_web.handler = [this](const LdRequest &r, LdReply reply) { handleShare(r, reply); };

    // MultiDrop, when MangoOS's service runs: AirDrop, Quick Share and LocalSend.
    m_md = new MultiDropLink(this);
    connect(m_md, &MultiDropLink::connectedChanged, this, &LocalDrop::multiDropConnected);
    connect(m_md, &MultiDropLink::event, this, &LocalDrop::multiDropEvent);
    connect(this, &LocalDrop::settingsChanged, this, &LocalDrop::writeMultiDropConfig);
    writeMultiDropConfig();
}

LocalDrop::~LocalDrop()
{
    // Unfinished downloads don't stay behind as .part files.
    for (InFile &f : m_in.files)
        if (f.file && !f.done) f.file->remove();
}

// ---- Identity ----------------------------------------------------------------------------------------
QString LocalDrop::dataDir() const
{
    return QStandardPaths::writableLocation(QStandardPaths::GenericDataLocation) + QStringLiteral("/mangoos/localdrop");
}

void LocalDrop::loadIdentity()
{
    // A self-signed certificate is this computer's LocalSend identity: its
    // SHA-256 is the fingerprint others check. Made once (or taken over from a
    // LocalSend app that was used here, so devices that know it still do).
    const QString dir = dataDir(), certPath = dir + QStringLiteral("/cert.pem"), keyPath = dir + QStringLiteral("/key.pem");
    QDir().mkpath(dir);
    if (!QFileInfo::exists(certPath) || !QFileInfo::exists(keyPath)) {
        QFile prefs(QDir::homePath() + QStringLiteral("/.var/app/org.localsend.localsend_app/data/org.localsend.localsend_app/shared_preferences.json"));
        QJsonObject security;
        if (prefs.open(QIODevice::ReadOnly)) {
            const QJsonValue v = QJsonDocument::fromJson(prefs.readAll()).object().value(QStringLiteral("flutter.ls_security_context"));
            security = v.isString() ? QJsonDocument::fromJson(v.toString().toUtf8()).object() : v.toObject();
        }
        const QByteArray cert = security.value(QStringLiteral("certificate")).toString().toLatin1();
        const QByteArray key = security.value(QStringLiteral("privateKey")).toString().toLatin1();
        if (!cert.isEmpty() && !key.isEmpty()) {
            QSaveFile k(keyPath);
            if (k.open(QIODevice::WriteOnly)) { k.setPermissions(QFileDevice::ReadOwner | QFileDevice::WriteOwner); k.write(key); k.commit(); }
            QSaveFile c(certPath);
            if (c.open(QIODevice::WriteOnly)) { c.write(cert); c.commit(); }
        } else {
            QProcess openssl;
            openssl.start(QStringLiteral("openssl"), {QStringLiteral("req"), QStringLiteral("-x509"), QStringLiteral("-newkey"), QStringLiteral("rsa:2048"),
                QStringLiteral("-nodes"), QStringLiteral("-sha256"), QStringLiteral("-days"), QStringLiteral("36500"), QStringLiteral("-subj"), QStringLiteral("/CN=LocalDrop"),
                QStringLiteral("-keyout"), keyPath, QStringLiteral("-out"), certPath});
            openssl.waitForFinished(30000);
            QFile::setPermissions(keyPath, QFileDevice::ReadOwner | QFileDevice::WriteOwner);
        }
    }
    QFile c(certPath), k(keyPath);
    const QSslCertificate cert(c.open(QIODevice::ReadOnly) ? c.readAll() : QByteArray());
    const QByteArray keyPem = k.open(QIODevice::ReadOnly) ? k.readAll() : QByteArray();
    QSslKey key(keyPem, QSsl::Rsa);
    if (key.isNull()) key = QSslKey(keyPem, QSsl::Ec);
    m_ssl = QSslConfiguration::defaultConfiguration();
    // Self-signed everywhere: identities are checked against fingerprints.
    m_ssl.setPeerVerifyMode(QSslSocket::QueryPeer);
    if (!cert.isNull() && !key.isNull()) {
        m_ssl.setLocalCertificate(cert);
        m_ssl.setPrivateKey(key);
        m_fingerprint = upperHash(cert);
    } else {
        m_fingerprint = QUuid::createUuid().toString(QUuid::WithoutBraces);
    }
}

QString LocalDrop::name() const
{
    // As macOS names a Mac: "Chris's Legion".
    QString owner = qEnvironmentVariable("USER");
    if (!owner.isEmpty()) owner[0] = owner[0].toUpper();
    QFile family(QStringLiteral("/sys/class/dmi/id/product_family"));
    QString model = family.open(QIODevice::ReadOnly) ? QString::fromUtf8(family.readAll()).trimmed().section(QLatin1Char(' '), 0, 0) : QString();
    if (model.isEmpty() || model.contains(QLatin1String("To be filled"))) model = tr("Computer");
    const QString fallback = owner.isEmpty() ? model : tr("%1's %2").arg(owner, model);
    return m_settings->value(QStringLiteral("LocalDrop/Name"), fallback).toString();
}

QUrl LocalDrop::destination() const
{
    const QString d = m_settings->value(QStringLiteral("LocalDrop/Destination")).toString();
    return QUrl::fromLocalFile(d.isEmpty() ? QStandardPaths::writableLocation(QStandardPaths::DownloadLocation) : d);
}
QString LocalDrop::quickSave() const { return m_settings->value(QStringLiteral("LocalDrop/QuickSave"), QStringLiteral("off")).toString(); }
bool LocalDrop::requirePin() const { return m_settings->value(QStringLiteral("LocalDrop/RequirePin"), false).toBool(); }
QString LocalDrop::pin() const { return m_settings->value(QStringLiteral("LocalDrop/Pin")).toString(); }
bool LocalDrop::saveHistory() const { return m_settings->value(QStringLiteral("LocalDrop/SaveHistory"), true).toBool(); }

void LocalDrop::setName(const QString &n)
{
    const QString v = n.trimmed().left(64);
    if (v.isEmpty()) m_settings->remove(QStringLiteral("LocalDrop/Name"));
    else m_settings->setValue(QStringLiteral("LocalDrop/Name"), v);
    Q_EMIT settingsChanged();
    announce();
}
void LocalDrop::setDestination(const QUrl &folder)
{
    if (!folder.isLocalFile()) return;
    m_settings->setValue(QStringLiteral("LocalDrop/Destination"), folder.toLocalFile());
    Q_EMIT settingsChanged();
}
void LocalDrop::setQuickSave(const QString &who)
{
    if (who != QLatin1String("off") && who != QLatin1String("favorites") && who != QLatin1String("everyone")) return;
    m_settings->setValue(QStringLiteral("LocalDrop/QuickSave"), who);
    Q_EMIT settingsChanged();
}
void LocalDrop::setRequirePin(bool on, const QString &p)
{
    m_settings->setValue(QStringLiteral("LocalDrop/RequirePin"), on && !p.trimmed().isEmpty());
    m_settings->setValue(QStringLiteral("LocalDrop/Pin"), p.trimmed());
    Q_EMIT settingsChanged();
}
void LocalDrop::setSaveHistory(bool on)
{
    m_settings->setValue(QStringLiteral("LocalDrop/SaveHistory"), on);
    Q_EMIT settingsChanged();
}

QJsonObject LocalDrop::info(bool announce) const
{
    QJsonObject o{{QStringLiteral("alias"), name()}, {QStringLiteral("version"), QStringLiteral("2.1")},
                  {QStringLiteral("deviceModel"), m_model}, {QStringLiteral("deviceType"), m_type},
                  {QStringLiteral("fingerprint"), m_fingerprint}, {QStringLiteral("port"), int(kPort)},
                  {QStringLiteral("protocol"), QStringLiteral("https")}, {QStringLiteral("download"), false}};
    if (announce) o.insert(QStringLiteral("announce"), true);
    return o;
}

// ---- Finding devices ------------------------------------------------------------------------------
void LocalDrop::openSockets()
{
    if (m_udp) return;
    // Devices announce themselves on LocalSend's multicast group.
    m_udp = new QUdpSocket(this);
    if (m_udp->bind(QHostAddress::AnyIPv4, kPort, QUdpSocket::ShareAddress | QUdpSocket::ReuseAddressHint)) {
        for (const QNetworkInterface &iface : QNetworkInterface::allInterfaces()) {
            const auto f = iface.flags();
            if ((f & QNetworkInterface::IsUp) && (f & QNetworkInterface::CanMulticast) && !(f & QNetworkInterface::IsLoopBack))
                m_udp->joinMulticastGroup(kGroup, iface);
        }
        connect(m_udp, &QUdpSocket::readyRead, this, &LocalDrop::readMulticast);
    }
}

void LocalDrop::readMulticast()
{
    while (m_udp->hasPendingDatagrams()) {
        const QNetworkDatagram d = m_udp->receiveDatagram();
        const QJsonObject o = QJsonDocument::fromJson(d.data()).object();
        if (o.isEmpty() || o.value(QStringLiteral("fingerprint")).toString().compare(m_fingerprint, Qt::CaseInsensitive) == 0)
            continue;
        QHostAddress from = d.senderAddress();
        bool ok = false;
        const quint32 v4 = from.toIPv4Address(&ok);
        if (ok) from = QHostAddress(v4);
        const QString ip = from.toString();
        found(ip, o);
        // A device saying hello gets an answer, so it sees this computer too
        // (only while discoverable): over HTTPS, or by multicast if that fails.
        if (o.value(QStringLiteral("announce")).toBool() && m_mode != QLatin1String("off")) {
            const int port = o.value(QStringLiteral("port")).toInt(kPort);
            const bool https = o.value(QStringLiteral("protocol")).toString(QStringLiteral("https")) != QLatin1String("http");
            QNetworkRequest req = request(QUrl(QStringLiteral("%1://%2:%3/api/localsend/v2/register").arg(https ? QStringLiteral("https") : QStringLiteral("http"), ip).arg(port)));
            req.setHeader(QNetworkRequest::ContentTypeHeader, QStringLiteral("application/json"));
            req.setTransferTimeout(3000);
            QNetworkReply *r = m_net->post(req, json(info(false)));
            connect(r, &QNetworkReply::sslErrors, r, [r] { r->ignoreSslErrors(); });
            connect(r, &QNetworkReply::finished, this, [this, r] {
                r->deleteLater();
                if (r->error() != QNetworkReply::NoError && m_udp) {
                    QJsonObject me = info(false);
                    me.insert(QStringLiteral("announce"), false);
                    m_udp->writeDatagram(json(me), kGroup, kPort);
                }
            });
        }
    }
}

void LocalDrop::announce()
{
    // Only while this computer can be discovered: announcing tells others it's here.
    if (viaMultiDrop()) return;
    if (m_mode == QLatin1String("off") || !m_udp || !m_started) return;
    m_udp->writeDatagram(json(info(true)), kGroup, kPort);
}

void LocalDrop::probe(const QString &ip, int port, bool favorite)
{
    QNetworkRequest req = request(QUrl(QStringLiteral("https://%1:%2/api/localsend/v2/info").arg(ip).arg(port)));
    req.setTransferTimeout(favorite ? 3000 : 1500);
    QNetworkReply *reply = m_net->get(req);
    connect(reply, &QNetworkReply::sslErrors, reply, [reply] { reply->ignoreSslErrors(); });
    if (m_pendingScans++ == 0) Q_EMIT scanningChanged();
    connect(reply, &QNetworkReply::finished, this, [this, reply, ip, port] {
        reply->deleteLater();
        if (reply->error() == QNetworkReply::NoError) {
            QJsonObject o = QJsonDocument::fromJson(reply->readAll()).object();
            // The certificate must be the one the device's fingerprint names.
            const QString cert = upperHash(reply->sslConfiguration().peerCertificate());
            if (!o.isEmpty() && o.value(QStringLiteral("fingerprint")).toString().toUpper() == cert && cert != m_fingerprint) {
                o.insert(QStringLiteral("port"), port);
                o.insert(QStringLiteral("protocol"), QStringLiteral("https"));
                found(ip, o);
            }
        }
        if (--m_pendingScans == 0) Q_EMIT scanningChanged();
    });
}

void LocalDrop::scan()
{
    if (viaMultiDrop()) { multiDropRefresh(); return; }
    announce();
    // Ask every address on this computer's networks (a /24 around each of its
    // addresses) for its LocalSend info. GET /info is read-only: it doesn't
    // make this computer show up on theirs.
    QSet<QString> mine, asked;
    QList<QHostAddress> targets;
    for (const QNetworkInterface &iface : QNetworkInterface::allInterfaces()) {
        if (!(iface.flags() & QNetworkInterface::IsUp) || (iface.flags() & QNetworkInterface::IsLoopBack)) continue;
        const QString n = iface.name();
        if (n.startsWith(QLatin1String("docker")) || n.startsWith(QLatin1String("virbr")) || n.startsWith(QLatin1String("veth"))
            || n.startsWith(QLatin1String("podman")) || n.startsWith(QLatin1String("tailscale")))
            continue;
        for (const QNetworkAddressEntry &e : iface.addressEntries()) {
            if (e.ip().protocol() != QAbstractSocket::IPv4Protocol || e.prefixLength() < 20) continue;
            mine.insert(e.ip().toString());
            const quint32 base = e.ip().toIPv4Address() & 0xFFFFFF00u;
            for (quint32 h = 1; h < 255; ++h) targets << QHostAddress(base | h);
        }
    }
    for (const QHostAddress &a : std::as_const(targets)) {
        const QString ip = a.toString();
        if (mine.contains(ip) || asked.contains(ip)) continue;
        asked.insert(ip);
        probe(ip, kPort, false);
    }
    // Favourites added by address may be on another network.
    for (const QVariant &v : std::as_const(m_favorites)) {
        const QVariantMap f = v.toMap();
        const QString ip = f.value(QStringLiteral("ip")).toString();
        if (!ip.isEmpty() && !asked.contains(ip)) { asked.insert(ip); probe(ip, f.value(QStringLiteral("port"), kPort).toInt(), true); }
    }
}

void LocalDrop::found(const QString &ip, const QJsonObject &o)
{
    if (viaMultiDrop()) return;     // MultiDrop lists the devices
    // One device on several networks (Wi-Fi and Ethernet) shows once.
    const QString fp = o.value(QStringLiteral("fingerprint")).toString();
    for (auto it = m_devices.begin(); it != m_devices.end(); ++it) {
        if (it.key() != ip && !fp.isEmpty() && it->fingerprint.compare(fp, Qt::CaseInsensitive) == 0) {
            it->seen = QDateTime::currentDateTimeUtc();
            return;
        }
    }
    Device &d = m_devices[ip];
    d.ip = ip;
    d.alias = o.value(QStringLiteral("alias")).toString(ip);
    d.model = o.value(QStringLiteral("deviceModel")).toString();
    d.type = o.value(QStringLiteral("deviceType")).toString(QStringLiteral("desktop"));
    if (!fp.isEmpty()) d.fingerprint = fp;
    d.port = o.value(QStringLiteral("port")).toInt(kPort);
    d.https = o.value(QStringLiteral("protocol")).toString(QStringLiteral("https")) != QLatin1String("http");
    d.seen = QDateTime::currentDateTimeUtc();
    emitDevices();
}

void LocalDrop::prune()
{
    const QDateTime old = QDateTime::currentDateTimeUtc().addSecs(-30);
    bool changed = false;
    for (auto it = m_devices.begin(); it != m_devices.end();) {
        if (it->seen < old && it->state.isEmpty() && it.key() != m_in.deviceId) { it = m_devices.erase(it); changed = true; }
        else ++it;
    }
    if (changed) emitDevices();
}

void LocalDrop::setWatching(bool watching)
{
    if (m_watching == watching) return;
    m_watching = watching;
    openSockets();
    if (watching) { scan(); m_scanTimer.start(); }
    else m_scanTimer.stop();
    // A card that can't keep Wi-Fi beside AirDrop has its radio up only while the pane is open.
    if (wifiOrAirDrop()) multiDropAirDrop();
}

// The Wi-Fi card does AirDrop or Wi-Fi, not both: Owly runs it in exclusive
// mode, which takes Wi-Fi down while the radio is up (every Intel card so
// far, the AX201 too). Then AirDrop's radio comes up only while the AirDrop
// pane is open, as macOS looks for AirDrop devices while its window is
// open, so being discoverable never leaves the computer without Wi-Fi.
bool LocalDrop::wifiOrAirDrop() const
{
    const QVariant keeps = m_airdrop.value(QStringLiteral("keepsWifi"));
    return keeps.isValid() && !keeps.isNull() && !keeps.toBool();
}

QVariantList LocalDrop::devices() const
{
    QList<const Device *> list;
    for (const Device &d : m_devices) list << &d;
    std::sort(list.begin(), list.end(), [](const Device *a, const Device *b) { return a->alias.localeAwareCompare(b->alias) < 0; });
    QVariantList out;
    for (const Device *d : list)
        out << QVariantMap{{QStringLiteral("id"), d->ip}, {QStringLiteral("alias"), d->alias},
                           {QStringLiteral("model"), d->model}, {QStringLiteral("type"), d->type},
                           {QStringLiteral("favorite"), isFavorite(d->fingerprint)},
                           {QStringLiteral("state"), d->state}, {QStringLiteral("progress"), d->progress},
                           {QStringLiteral("message"), d->message}};
    return out;
}

void LocalDrop::emitDevices()
{
    if (!m_emitTimer.isActive()) m_emitTimer.start();
}

// ---- Favourites, devices by address ---------------------------------------------------------------
bool LocalDrop::isFavorite(const QString &fp) const
{
    if (fp.isEmpty()) return false;
    for (const QVariant &v : m_favorites)
        if (v.toMap().value(QStringLiteral("fingerprint")).toString().compare(fp, Qt::CaseInsensitive) == 0) return true;
    return false;
}

void LocalDrop::saveFavorites()
{
    m_settings->setValue(QStringLiteral("LocalDrop/Favorites"), QJsonDocument(QJsonArray::fromVariantList(m_favorites)).toJson(QJsonDocument::Compact));
    m_settings->sync();
    Q_EMIT favoritesChanged();
    emitDevices();
}

void LocalDrop::toggleFavorite(const QString &id)
{
    if (!m_devices.contains(id)) return;
    const Device &d = m_devices[id];
    if (d.fingerprint.isEmpty()) return;
    if (isFavorite(d.fingerprint)) { removeFavorite(d.fingerprint); return; }
    m_favorites << QVariantMap{{QStringLiteral("fingerprint"), d.fingerprint}, {QStringLiteral("alias"), d.alias},
                               {QStringLiteral("ip"), d.ip}, {QStringLiteral("port"), d.port}};
    saveFavorites();
}

void LocalDrop::removeFavorite(const QString &fp)
{
    for (int i = m_favorites.size() - 1; i >= 0; --i)
        if (m_favorites[i].toMap().value(QStringLiteral("fingerprint")).toString().compare(fp, Qt::CaseInsensitive) == 0) m_favorites.removeAt(i);
    saveFavorites();
}

void LocalDrop::addDevice(const QString &address)
{
    // "192.168.1.20" or "192.168.1.20:53317"
    const QString a = address.trimmed();
    const QString host = a.section(QLatin1Char(':'), 0, 0);
    const int port = a.contains(QLatin1Char(':')) ? a.section(QLatin1Char(':'), 1).toInt() : kPort;
    if (QHostAddress(host).isNull() || port <= 0) { Q_EMIT addDeviceResult(false, tr("Enter an address like 192.168.1.20.")); return; }
    QNetworkRequest req = request(QUrl(QStringLiteral("https://%1:%2/api/localsend/v2/info").arg(host).arg(port)));
    req.setTransferTimeout(4000);
    QNetworkReply *reply = m_net->get(req);
    connect(reply, &QNetworkReply::sslErrors, reply, [reply] { reply->ignoreSslErrors(); });
    connect(reply, &QNetworkReply::finished, this, [this, reply, host, port] {
        reply->deleteLater();
        QJsonObject o = QJsonDocument::fromJson(reply->readAll()).object();
        const QString cert = upperHash(reply->sslConfiguration().peerCertificate());
        if (reply->error() != QNetworkReply::NoError || o.isEmpty() || o.value(QStringLiteral("fingerprint")).toString().toUpper() != cert) {
            Q_EMIT addDeviceResult(false, tr("No LocalSend device answered at %1.").arg(host));
            return;
        }
        o.insert(QStringLiteral("port"), port);
        o.insert(QStringLiteral("protocol"), QStringLiteral("https"));
        found(host, o);
        if (!isFavorite(cert)) {
            m_favorites << QVariantMap{{QStringLiteral("fingerprint"), cert}, {QStringLiteral("alias"), o.value(QStringLiteral("alias")).toString(host)},
                                       {QStringLiteral("ip"), host}, {QStringLiteral("port"), port}};
            saveFavorites();
        }
        Q_EMIT addDeviceResult(true, o.value(QStringLiteral("alias")).toString(host));
    });
}

// ---- Sending ----------------------------------------------------------------------------------------
QNetworkRequest LocalDrop::request(const QUrl &url) const
{
    QNetworkRequest req(url);
    req.setSslConfiguration(m_ssl);
    return req;
}

QUrl LocalDrop::api(const Device &d, const QString &path) const
{
    return QUrl(QStringLiteral("%1://%2:%3/api/localsend/v2/%4").arg(d.https ? QStringLiteral("https") : QStringLiteral("http"), d.ip).arg(d.port).arg(path));
}

bool LocalDrop::trusted(const Device &d, QNetworkReply *reply) const
{
    if (!d.https) return true;
    return upperHash(reply->sslConfiguration().peerCertificate()).compare(d.fingerprint, Qt::CaseInsensitive) == 0;
}

void LocalDrop::send(const QString &id, const QVariantList &urls)
{
    if (!m_devices.contains(id) || m_devices[id].reply) return;
    if (!m_devices[id].mdTarget.isEmpty()) {
        QStringList paths;
        for (const QVariant &v : urls) {
            const QUrl u = v.toUrl().isValid() && !v.toUrl().scheme().isEmpty() ? v.toUrl() : QUrl::fromUserInput(v.toString());
            if (u.isLocalFile() && QFileInfo::exists(u.toLocalFile())) paths << QFileInfo(u.toLocalFile()).absoluteFilePath();
        }
        if (paths.isEmpty()) return;
        m_devices[id].mdSendPaths = paths;
        m_devices[id].mdSendText.clear();
        multiDropSend(id, {{QStringLiteral("paths"), QJsonArray::fromStringList(paths)}});
        return;
    }
    // Files and folders (a folder's files keep their place inside it).
    QJsonObject files;
    QHash<QString, Outgoing> data;
    QMimeDatabase mimes;
    auto add = [&](const QString &path, const QString &n) {
        const QFileInfo fi(path);
        const QString fid = QUuid::createUuid().toString(QUuid::WithoutBraces);
        files.insert(fid, QJsonObject{{QStringLiteral("id"), fid}, {QStringLiteral("fileName"), n},
                                      {QStringLiteral("size"), fi.size()},
                                      {QStringLiteral("fileType"), mimes.mimeTypeForFile(fi).name()}});
        data.insert(fid, Outgoing{path, {}});
    };
    for (const QVariant &v : urls) {
        const QUrl u = v.toUrl().isValid() && !v.toUrl().scheme().isEmpty() ? v.toUrl() : QUrl::fromUserInput(v.toString());
        if (!u.isLocalFile()) continue;
        const QFileInfo fi(u.toLocalFile());
        if (fi.isDir()) {
            QDirIterator it(fi.absoluteFilePath(), QDir::Files | QDir::Hidden | QDir::NoSymLinks, QDirIterator::Subdirectories);
            while (it.hasNext()) {
                const QString p = it.next();
                add(p, fi.fileName() + QLatin1Char('/') + QDir(fi.absoluteFilePath()).relativeFilePath(p));
            }
        } else if (fi.isFile()) {
            add(fi.absoluteFilePath(), fi.fileName());
        }
    }
    if (!files.isEmpty()) prepare(id, files, data, {});
}

void LocalDrop::sendText(const QString &id, const QString &text)
{
    if (!m_devices.contains(id) || m_devices[id].reply || text.isEmpty()) return;
    if (!m_devices[id].mdTarget.isEmpty()) {
        m_devices[id].mdSendPaths.clear();
        m_devices[id].mdSendText = text;
        multiDropSend(id, {{QStringLiteral("text"), text}});
        return;
    }
    // LocalSend's message: one text file whose preview is the text.
    const QString fid = QUuid::createUuid().toString(QUuid::WithoutBraces);
    const QByteArray bytes = text.toUtf8();
    QJsonObject files{{fid, QJsonObject{{QStringLiteral("id"), fid}, {QStringLiteral("fileName"), fid + QStringLiteral(".txt")},
                                        {QStringLiteral("size"), bytes.size()}, {QStringLiteral("fileType"), QStringLiteral("text/plain")},
                                        {QStringLiteral("preview"), text}}}};
    prepare(id, files, {{fid, Outgoing{{}, bytes}}}, {});
}

void LocalDrop::sendPin(const QString &id, const QString &p)
{
    if (!m_devices.contains(id)) return;
    Device &d = m_devices[id];
    if (!d.mdTarget.isEmpty()) {
        QJsonObject what{{QStringLiteral("pin"), p}};
        if (!d.mdSendPaths.isEmpty()) what.insert(QStringLiteral("paths"), QJsonArray::fromStringList(d.mdSendPaths));
        if (!d.mdSendText.isEmpty()) what.insert(QStringLiteral("text"), d.mdSendText);
        multiDropSend(id, what);
        return;
    }
    if (d.pendingFiles.isEmpty()) return;
    prepare(id, d.pendingFiles, d.pendingData, p);
}

void LocalDrop::prepare(const QString &id, const QJsonObject &files, const QHash<QString, Outgoing> &data, const QString &p)
{
    Device &d = m_devices[id];
    qint64 total = 0;
    for (const QJsonValue &f : files) total += f.toObject().value(QStringLiteral("size")).toInteger();
    QUrl url = api(d, QStringLiteral("prepare-upload"));
    if (!p.isEmpty()) url.setQuery(QStringLiteral("pin=") + QString::fromLatin1(QUrl::toPercentEncoding(p)));
    QNetworkRequest req = request(url);
    req.setHeader(QNetworkRequest::ContentTypeHeader, QStringLiteral("application/json"));
    d.state = QStringLiteral("waiting");
    d.message = tr("Waiting…");
    d.progress = 0;
    d.total = total;
    d.done = 0;
    d.queue.clear();
    d.tokens.clear();
    d.session.clear();
    d.pendingFiles = files;
    d.pendingData = data;
    QNetworkReply *reply = m_net->post(req, json(QJsonObject{{QStringLiteral("info"), info(false)}, {QStringLiteral("files"), files}}));
    d.reply = reply;
    connect(reply, &QNetworkReply::sslErrors, reply, [reply] { reply->ignoreSslErrors(); });
    connect(reply, &QNetworkReply::finished, this, [this, reply, id] {
        reply->deleteLater();
        if (!m_devices.contains(id)) return;
        Device &d = m_devices[id];
        d.reply = nullptr;
        if (d.state.isEmpty()) return;  // cancelled
        if (reply->error() != QNetworkReply::NoError && reply->attribute(QNetworkRequest::HttpStatusCodeAttribute).isNull()) {
            finish(id, QStringLiteral("failed"), tr("Couldn't connect"));
            return;
        }
        if (!trusted(d, reply)) { finish(id, QStringLiteral("failed"), tr("Couldn't verify this device")); return; }
        const int status = reply->attribute(QNetworkRequest::HttpStatusCodeAttribute).toInt();
        if (status == 204) { finish(id, QStringLiteral("sent"), tr("Sent")); return; }
        if (status == 403) { finish(id, QStringLiteral("declined"), tr("Declined")); return; }
        if (status == 401) {
            // A PIN is needed: LocalDrop asks for it over the bubble.
            d.state = QStringLiteral("pin");
            d.message = tr("Needs a PIN");
            emitDevices();
            return;
        }
        if (status == 409) { finish(id, QStringLiteral("failed"), tr("Busy")); return; }
        if (status == 429) { finish(id, QStringLiteral("failed"), tr("Too many tries")); return; }
        if (status != 200) { finish(id, QStringLiteral("failed"), tr("Couldn't send")); return; }
        const QJsonObject o = QJsonDocument::fromJson(reply->readAll()).object();
        d.session = o.value(QStringLiteral("sessionId")).toString();
        const QJsonObject tokens = o.value(QStringLiteral("files")).toObject();
        // Only the files the receiver chose come back with a token.
        qint64 chosen = 0;
        for (auto it = tokens.begin(); it != tokens.end(); ++it) {
            d.tokens.insert(it.key(), it.value().toString());
            d.queue << qMakePair(it.key(), d.pendingData.value(it.key()));
            chosen += d.pendingFiles.value(it.key()).toObject().value(QStringLiteral("size")).toInteger();
        }
        d.total = chosen;
        d.state = QStringLiteral("sending");
        d.message = tr("Sending…");
        emitDevices();
        uploadNext(id);
    });
    emitDevices();
}

void LocalDrop::uploadNext(const QString &id)
{
    Device &d = m_devices[id];
    if (d.queue.isEmpty()) { finish(id, QStringLiteral("sent"), tr("Sent")); return; }
    const auto [fid, out] = d.queue.takeFirst();
    QIODevice *body = nullptr;
    if (!out.path.isEmpty()) {
        auto *file = new QFile(out.path);
        if (!file->open(QIODevice::ReadOnly)) { delete file; uploadNext(id); return; }
        body = file;
    }
    QUrl url = api(d, QStringLiteral("upload"));
    QUrlQuery q;
    q.addQueryItem(QStringLiteral("sessionId"), d.session);
    q.addQueryItem(QStringLiteral("fileId"), fid);
    q.addQueryItem(QStringLiteral("token"), d.tokens.value(fid));
    url.setQuery(q);
    QNetworkRequest req = request(url);
    req.setHeader(QNetworkRequest::ContentTypeHeader, QStringLiteral("application/octet-stream"));
    const qint64 size = body ? body->size() : out.data.size();
    req.setHeader(QNetworkRequest::ContentLengthHeader, size);
    QNetworkReply *reply = body ? m_net->post(req, body) : m_net->post(req, out.data);
    if (body) body->setParent(reply);
    d.reply = reply;
    connect(reply, &QNetworkReply::sslErrors, reply, [reply] { reply->ignoreSslErrors(); });
    connect(reply, &QNetworkReply::uploadProgress, this, [this, id](qint64 sent, qint64) {
        if (!m_devices.contains(id)) return;
        Device &d = m_devices[id];
        d.progress = d.total > 0 ? double(d.done + sent) / double(d.total) : 1.0;
        emitDevices();
    });
    connect(reply, &QNetworkReply::finished, this, [this, reply, id, size] {
        reply->deleteLater();
        if (!m_devices.contains(id)) return;
        Device &d = m_devices[id];
        d.reply = nullptr;
        if (d.state.isEmpty()) return;  // cancelled
        if (!trusted(d, reply) || reply->error() != QNetworkReply::NoError) {
            finish(id, QStringLiteral("failed"), tr("Couldn't send"));
            return;
        }
        d.done += size;
        uploadNext(id);
    });
}

void LocalDrop::finish(const QString &id, const QString &state, const QString &message)
{
    Device &d = m_devices[id];
    d.state = state;
    d.message = message;
    d.progress = state == QLatin1String("sent") || state == QLatin1String("received") ? 1.0 : d.progress;
    d.queue.clear();
    d.pendingFiles = {};
    d.pendingData.clear();
    emitDevices();
    // The result shows for a few seconds, as AirDrop's does.
    QTimer::singleShot(6000, this, [this, id, state] {
        if (!m_devices.contains(id) || m_devices[id].state != state) return;
        Device &d = m_devices[id];
        d.state.clear();
        d.message.clear();
        d.progress = 0;
        emitDevices();
    });
}

void LocalDrop::cancel(const QString &id)
{
    if (!m_devices.contains(id)) return;
    Device &d = m_devices[id];
    if (!d.mdJob.isEmpty()) m_md->call("POST", QStringLiteral("/api/jobs/%1/cancel").arg(d.mdJob));
    d.mdJob.clear();
    d.mdSendPaths.clear();
    d.mdSendText.clear();
    const QString session = d.session;
    d.state.clear();
    d.message.clear();
    d.progress = 0;
    d.queue.clear();
    d.pendingFiles = {};
    d.pendingData.clear();
    if (d.reply) d.reply->abort();
    if (!session.isEmpty()) {
        QUrl url = api(d, QStringLiteral("cancel"));
        url.setQuery(QStringLiteral("sessionId=") + session);
        QNetworkReply *r = m_net->post(request(url), QByteArray());
        connect(r, &QNetworkReply::sslErrors, r, [r] { r->ignoreSslErrors(); });
        connect(r, &QNetworkReply::finished, r, &QObject::deleteLater);
    }
    d.session.clear();
    emitDevices();
}

// ---- Receiving: LocalDrop answers LocalSend's requests -----------------------------------------------
void LocalDrop::listen()
{
    if (!m_started || m_server.isListening() || viaMultiDrop()) return;
    // MultiDrop is installed: give its service time to start, so the two
    // don't both claim LocalSend's port; LocalDrop's engine is the fallback.
    if (!m_mdWaited && !QStandardPaths::findExecutable(QStringLiteral("multidropd")).isEmpty()) {
        m_mdWaited = true;
        QTimer::singleShot(10000, this, &LocalDrop::listen);
        return;
    }
    if (m_server.listen(kPort, &m_ssl)) {
        if (m_engine != QLatin1String("ready")) { m_engine = QStringLiteral("ready"); Q_EMIT engineChanged(); }
        announce();
        m_announceTimer.start();
        return;
    }
    // The port is taken: the LocalSend app, from before LocalDrop received
    // by itself. LocalDrop replaces it, so it's closed once, automatically.
    if (!m_tookOver) { m_tookOver = true; takeOver(); return; }
    m_engine = QStringLiteral("busy");
    Q_EMIT engineChanged();
}

void LocalDrop::takeOver()
{
    QProcess::execute(QStringLiteral("flatpak"), {QStringLiteral("kill"), QStringLiteral("org.localsend.localsend_app")});
    QTimer::singleShot(1500, this, &LocalDrop::listen);
}

void LocalDrop::stopListening()
{
    m_announceTimer.stop();
    if (m_in.state == QLatin1String("asking")) endIncoming(QStringLiteral("cancelled"));
    m_server.close();
}

void LocalDrop::handle(const LdRequest &req, LdReply reply)
{
    if (!req.path.startsWith(kApi)) { reply.send(404); return; }
    const QString what = req.path.mid(kApi.size());
    const QString ip = [&] { bool ok = false; const quint32 v4 = req.peer.toIPv4Address(&ok); return ok ? QHostAddress(v4).toString() : req.peer.toString(); }();
    if (what == QLatin1String("info") && req.method == QLatin1String("GET")) {
        reply.send(200, json(info(false)));
    } else if (what == QLatin1String("register") && req.method == QLatin1String("POST")) {
        QJsonObject o = QJsonDocument::fromJson(req.body).object();
        if (!req.peerCertificate.isNull()) o.insert(QStringLiteral("fingerprint"), upperHash(req.peerCertificate));
        if (!o.isEmpty() && o.value(QStringLiteral("fingerprint")).toString() != m_fingerprint) found(ip, o);
        reply.send(200, json(info(false)));
    } else if (what == QLatin1String("prepare-upload") && req.method == QLatin1String("POST")) {
        prepareUpload(req, reply);
    } else if (what == QLatin1String("upload") && req.method == QLatin1String("POST")) {
        const QString fid = req.query.queryItemValue(QStringLiteral("fileId"));
        if (req.query.queryItemValue(QStringLiteral("sessionId")) != m_in.session || !m_in.files.contains(fid)) { reply.send(403); return; }
        InFile &f = m_in.files[fid];
        if (!f.file || f.file->size() != f.size) {
            if (f.file) { f.file->remove(); f.file->deleteLater(); f.file = nullptr; }
            reply.send(500);
            return;
        }
        // Complete: it gets its real name.
        QFile::remove(f.target);
        f.file->rename(f.target);
        f.file->deleteLater();
        f.file = nullptr;
        f.done = true;
        reply.send(200);
        checkReceived();
    } else if (what == QLatin1String("cancel") && req.method == QLatin1String("POST")) {
        if (!m_in.state.isEmpty() && req.query.queryItemValue(QStringLiteral("sessionId")) == m_in.session)
            endIncoming(QStringLiteral("cancelled"));
        else if (m_in.state == QLatin1String("asking") && m_in.deviceId == ip)
            endIncoming(QStringLiteral("cancelled"));
        reply.send(200);
    } else {
        reply.send(404);
    }
}

QIODevice *LocalDrop::sink(const LdRequest &req)
{
    if (req.path != kApi + QStringLiteral("upload")) return nullptr;
    const QString fid = req.query.queryItemValue(QStringLiteral("fileId"));
    if (m_in.state != QLatin1String("receiving") || req.query.queryItemValue(QStringLiteral("sessionId")) != m_in.session
        || !m_in.files.contains(fid) || m_in.files[fid].token != req.query.queryItemValue(QStringLiteral("token")) || m_in.files[fid].done) {
        // Not ours to keep: read and dropped.
        auto *null = new QFile(QStringLiteral("/dev/null"), this);
        null->open(QIODevice::WriteOnly);
        connect(null, &QIODevice::aboutToClose, null, &QObject::deleteLater);
        return null;
    }
    InFile &f = m_in.files[fid];
    QDir().mkpath(QFileInfo(f.part).absolutePath());
    if (f.file) { f.file->remove(); f.file->deleteLater(); }
    f.file = new QFile(f.part, this);
    f.file->open(QIODevice::WriteOnly | QIODevice::Truncate);
    return f.file;
}

void LocalDrop::prepareUpload(const LdRequest &req, LdReply reply)
{
    const QString ip = [&] { bool ok = false; const quint32 v4 = req.peer.toIPv4Address(&ok); return ok ? QHostAddress(v4).toString() : req.peer.toString(); }();
    // One at a time, as LocalSend.
    if (m_in.state == QLatin1String("asking") || m_in.state == QLatin1String("receiving")) { reply.send(409); return; }
    if (requirePin() && req.query.queryItemValue(QStringLiteral("pin")) != pin()) { reply.send(401); return; }
    const QJsonObject body = QJsonDocument::fromJson(req.body).object();
    QJsonObject sender = body.value(QStringLiteral("info")).toObject();
    const QJsonObject files = body.value(QStringLiteral("files")).toObject();
    if (sender.isEmpty() || files.isEmpty()) { reply.send(400); return; }
    // Who's asking: the certificate they connected with, when they showed one.
    if (!req.peerCertificate.isNull()) sender.insert(QStringLiteral("fingerprint"), upperHash(req.peerCertificate));
    found(ip, sender);

    m_in = Incoming{};
    m_in.session = QUuid::createUuid().toString(QUuid::WithoutBraces);
    m_in.deviceId = ip;
    m_in.alias = sender.value(QStringLiteral("alias")).toString(ip);
    m_in.model = sender.value(QStringLiteral("deviceModel")).toString();
    m_in.fingerprint = sender.value(QStringLiteral("fingerprint")).toString();
    m_in.folder = destination().toLocalFile();
    for (auto it = files.begin(); it != files.end(); ++it) {
        const QJsonObject f = it.value().toObject();
        InFile in;
        in.id = it.key();
        in.name = safeRelative(f.value(QStringLiteral("fileName")).toString(in.id));
        in.size = f.value(QStringLiteral("size")).toInteger();
        in.type = f.value(QStringLiteral("fileType")).toString();
        in.preview = f.value(QStringLiteral("preview")).toString();
        m_in.size += in.size;
        m_in.files.insert(in.id, in);
        m_in.order << in.id;
    }
    // A message: one text file carrying its text.
    if (m_in.files.size() == 1) {
        const InFile &only = m_in.files.cbegin().value();
        if (only.type.startsWith(QLatin1String("text/")) && !only.preview.isEmpty()) { m_in.isText = true; m_in.text = only.preview; }
    }
    m_in.answer = reply;
    const QString qs = quickSave();
    const bool auto_ = !m_in.isText && (qs == QLatin1String("everyone") || (qs == QLatin1String("favorites") && isFavorite(m_in.fingerprint)));
    m_in.state = QStringLiteral("asking");
    if (auto_) { accept(); return; }
    Q_EMIT incomingChanged();
    Q_EMIT showRequested();
}

void LocalDrop::accept()
{
    if (m_in.state != QLatin1String("asking")) return;
    if (!m_in.mdOffer.isEmpty()) {
        m_md->call("POST", QStringLiteral("/api/offers/") + m_in.mdOffer, {{QStringLiteral("accept"), true}});
        if (m_in.isText) {
            if (saveHistory())
                addHistory({{QStringLiteral("kind"), QStringLiteral("text")}, {QStringLiteral("name"), m_in.text.left(200)},
                            {QStringLiteral("from"), m_in.alias}, {QStringLiteral("time"), QDateTime::currentDateTime().toString(Qt::ISODate)}});
            m_in.state = QStringLiteral("done");
            Q_EMIT incomingChanged();
            return;
        }
        startReceiving();
        return;
    }
    if (m_in.isText) {
        // Read: nothing to download (LocalSend's answer to a message).
        m_in.answer.send(204);
        if (saveHistory())
            addHistory({{QStringLiteral("kind"), QStringLiteral("text")}, {QStringLiteral("name"), m_in.text.left(200)},
                        {QStringLiteral("from"), m_in.alias}, {QStringLiteral("time"), QDateTime::currentDateTime().toString(Qt::ISODate)}});
        m_in.state = QStringLiteral("done");
        Q_EMIT incomingChanged();
        return;
    }
    // Where each file goes: the destination, folders kept, names made unique.
    QSet<QString> taken;
    QJsonObject tokens;
    for (const QString &id : std::as_const(m_in.order)) {
        InFile &f = m_in.files[id];
        f.token = QString::number(QRandomGenerator::system()->generate64(), 36);
        f.target = freePath(QDir(m_in.folder).filePath(f.name), taken);
        taken.insert(f.target);
        f.part = f.target + QStringLiteral(".part");
        tokens.insert(id, f.token);
    }
    m_in.answer.send(200, json(QJsonObject{{QStringLiteral("sessionId"), m_in.session}, {QStringLiteral("files"), tokens}}));
    startReceiving();
}

void LocalDrop::startReceiving()
{
    m_in.state = QStringLiteral("receiving");
    if (m_devices.contains(m_in.deviceId)) {
        Device &d = m_devices[m_in.deviceId];
        d.state = QStringLiteral("receiving");
        d.message = tr("Receiving…");
        d.progress = 0;
        emitDevices();
    }
    if (m_in.mdOffer.isEmpty()) m_progressTimer.start();     // MultiDrop reports progress itself
    Q_EMIT incomingChanged();
}

void LocalDrop::checkReceived()
{
    if (m_in.state != QLatin1String("receiving")) { m_progressTimer.stop(); return; }
    qint64 got = 0;
    bool all = true;
    for (const InFile &f : std::as_const(m_in.files)) {
        if (f.done) got += f.size;
        else { all = false; if (f.file) got += f.file->size(); }
    }
    m_in.progress = m_in.size > 0 ? double(got) / double(m_in.size) : 1.0;
    if (m_devices.contains(m_in.deviceId)) { m_devices[m_in.deviceId].progress = m_in.progress; emitDevices(); }
    if (all) {
        m_progressTimer.stop();
        if (saveHistory()) {
            const QString now = QDateTime::currentDateTime().toString(Qt::ISODate);
            for (const QString &id : std::as_const(m_in.order)) {
                const InFile &f = m_in.files[id];
                addHistory({{QStringLiteral("kind"), QStringLiteral("file")}, {QStringLiteral("name"), QFileInfo(f.target).fileName()},
                            {QStringLiteral("path"), f.target}, {QStringLiteral("size"), f.size},
                            {QStringLiteral("from"), m_in.alias}, {QStringLiteral("time"), now}});
            }
        }
        m_in.state = QStringLiteral("done");
        if (m_devices.contains(m_in.deviceId)) finish(m_in.deviceId, QStringLiteral("received"), tr("Received"));
        Q_EMIT incomingChanged();
        // As AirDrop: what arrived is shown in its folder. The pane's popup
        // offers it; it goes away by itself after a while.
        QTimer::singleShot(12000, this, [this, s = m_in.session] { if (m_in.session == s && m_in.state == QLatin1String("done")) dismissIncoming(); });
        return;
    }
    Q_EMIT incomingChanged();
}

void LocalDrop::decline()
{
    if (m_in.state != QLatin1String("asking")) return;
    if (!m_in.mdOffer.isEmpty()) m_md->call("POST", QStringLiteral("/api/offers/") + m_in.mdOffer, {{QStringLiteral("accept"), false}});
    else m_in.answer.send(m_in.isText ? 204 : 403);
    dismissIncoming();
}

void LocalDrop::cancelIncoming()
{
    if (m_in.state == QLatin1String("asking")) { decline(); return; }
    if (m_in.state != QLatin1String("receiving")) return;
    // Tell the sender, then stop.
    if (m_in.mdOffer.isEmpty() && m_devices.contains(m_in.deviceId)) {
        Device &d = m_devices[m_in.deviceId];
        QUrl url = api(d, QStringLiteral("cancel"));
        url.setQuery(QStringLiteral("sessionId=") + m_in.session);
        QNetworkReply *r = m_net->post(request(url), QByteArray());
        connect(r, &QNetworkReply::sslErrors, r, [r] { r->ignoreSslErrors(); });
        connect(r, &QNetworkReply::finished, r, &QObject::deleteLater);
    }
    endIncoming(QStringLiteral("cancelled"));
}

void LocalDrop::endIncoming(const QString &state, const QString &error)
{
    m_progressTimer.stop();
    for (InFile &f : m_in.files)
        if (f.file) { f.file->remove(); f.file->deleteLater(); f.file = nullptr; }
    if (m_in.state == QLatin1String("asking") && m_in.answer.isOpen()) m_in.answer.send(403);
    if (m_devices.contains(m_in.deviceId)) {
        Device &d = m_devices[m_in.deviceId];
        d.state.clear();
        d.message.clear();
        d.progress = 0;
        emitDevices();
    }
    m_in.state = state;
    m_in.error = error;
    Q_EMIT incomingChanged();
    QTimer::singleShot(4000, this, [this, s = m_in.session] { if (m_in.session == s && m_in.state != QLatin1String("asking") && m_in.state != QLatin1String("receiving")) dismissIncoming(); });
}

void LocalDrop::dismissIncoming()
{
    if (m_in.state == QLatin1String("receiving")) return;
    if (m_in.state == QLatin1String("asking") && m_in.answer.isOpen()) m_in.answer.send(m_in.isText ? 204 : 403);
    if (m_in.state == QLatin1String("asking") && !m_in.mdOffer.isEmpty())
        m_md->call("POST", QStringLiteral("/api/offers/") + m_in.mdOffer, {{QStringLiteral("accept"), false}});
    m_in = Incoming{};
    Q_EMIT incomingChanged();
}

QVariantMap LocalDrop::incoming() const
{
    if (m_in.state.isEmpty()) return {};
    QStringList names;
    QString firstPath;
    for (const QString &id : m_in.order) {
        const InFile &f = m_in.files[id];
        names << (f.target.isEmpty() ? f.name : QFileInfo(f.target).fileName());
        if (firstPath.isEmpty()) firstPath = f.target;
    }
    if (!m_in.mdPaths.isEmpty()) firstPath = m_in.mdPaths.first();
    return {{QStringLiteral("state"), m_in.state}, {QStringLiteral("deviceId"), m_in.deviceId}, {QStringLiteral("alias"), m_in.alias},
            {QStringLiteral("model"), m_in.model}, {QStringLiteral("count"), m_in.order.size()}, {QStringLiteral("size"), m_in.size},
            {QStringLiteral("names"), names}, {QStringLiteral("text"), m_in.text}, {QStringLiteral("isText"), m_in.isText},
            {QStringLiteral("progress"), m_in.progress}, {QStringLiteral("folder"), QUrl::fromLocalFile(m_in.folder)},
            {QStringLiteral("path"), firstPath.isEmpty() ? QUrl() : QUrl::fromLocalFile(firstPath)},
            {QStringLiteral("favorite"), isFavorite(m_in.fingerprint)}, {QStringLiteral("error"), m_in.error}};
}

void LocalDrop::copyText(const QString &text)
{
    if (auto *app = qobject_cast<QGuiApplication *>(QCoreApplication::instance())) app->clipboard()->setText(text);
}

// ---- History ------------------------------------------------------------------------------------------
void LocalDrop::addHistory(const QVariantMap &entry)
{
    m_history.prepend(entry);
    while (m_history.size() > 200) m_history.removeLast();
    saveHistoryFile();
}
void LocalDrop::saveHistoryFile()
{
    QDir().mkpath(dataDir());
    QSaveFile f(dataDir() + QStringLiteral("/history.json"));
    if (f.open(QIODevice::WriteOnly)) { f.write(QJsonDocument(QJsonArray::fromVariantList(m_history)).toJson(QJsonDocument::Compact)); f.commit(); }
    Q_EMIT historyChanged();
}
void LocalDrop::clearHistory() { m_history.clear(); saveHistoryFile(); }
void LocalDrop::removeHistory(int i) { if (i >= 0 && i < m_history.size()) { m_history.removeAt(i); saveHistoryFile(); } }

// ---- Share via Link: a page any browser nearby can download from --------------------------------------
QString LocalDrop::startShare(const QVariantList &urls)
{
    m_shareFiles.clear();
    for (const QVariant &v : urls) {
        const QUrl u = v.toUrl().isValid() && !v.toUrl().scheme().isEmpty() ? v.toUrl() : QUrl::fromUserInput(v.toString());
        if (!u.isLocalFile()) continue;
        const QFileInfo fi(u.toLocalFile());
        if (fi.isDir()) {
            QDirIterator it(fi.absoluteFilePath(), QDir::Files | QDir::NoSymLinks, QDirIterator::Subdirectories);
            while (it.hasNext()) {
                const QString p = it.next();
                m_shareFiles << qMakePair(fi.fileName() + QLatin1Char('/') + QDir(fi.absoluteFilePath()).relativeFilePath(p), p);
            }
        } else if (fi.isFile()) {
            m_shareFiles << qMakePair(fi.fileName(), fi.absoluteFilePath());
        }
    }
    if (m_shareFiles.isEmpty()) { stopShare(); return {}; }
    if (!m_web.isListening() && !m_web.listen(kWebPort, nullptr)) { stopShare(); return {}; }
    // An unguessable address: only people given the link can open it.
    m_shareToken = QString::number(QRandomGenerator::system()->generate64(), 36);
    m_shareLink = QStringLiteral("http://%1:%2/%3/").arg(lanAddress()).arg(kWebPort).arg(m_shareToken);
    Q_EMIT shareChanged();
    return m_shareLink;
}

void LocalDrop::stopShare()
{
    m_web.close();
    m_shareFiles.clear();
    m_shareToken.clear();
    m_shareLink.clear();
    Q_EMIT shareChanged();
}

QVariantList LocalDrop::shareItems() const
{
    QVariantList out;
    for (const auto &[n, p] : m_shareFiles) out << QVariantMap{{QStringLiteral("name"), n}, {QStringLiteral("size"), QFileInfo(p).size()}};
    return out;
}

void LocalDrop::handleShare(const LdRequest &req, LdReply reply)
{
    const QString prefix = QLatin1Char('/') + m_shareToken + QLatin1Char('/');
    if (m_shareToken.isEmpty() || req.method != QLatin1String("GET") || !req.path.startsWith(prefix)) { reply.send(404, "Not found", "text/plain"); return; }
    const QString rest = req.path.mid(prefix.size());
    if (rest.isEmpty()) {
        auto esc = [](const QString &s) { return s.toHtmlEscaped(); };
        QString rows;
        for (int i = 0; i < m_shareFiles.size(); ++i) {
            const qint64 size = QFileInfo(m_shareFiles[i].second).size();
            const QString human = size < 1024 * 1024 ? QStringLiteral("%1 KB").arg(std::max<qint64>(1, size / 1024)) : QStringLiteral("%1 MB").arg(size / 1048576.0, 0, 'f', 1);
            rows += QStringLiteral("<a class=row href=\"%1\" download><span>%2</span><small>%3</small></a>").arg(i).arg(esc(m_shareFiles[i].first), human);
        }
        const QString page = QStringLiteral(
            "<!doctype html><meta charset=utf-8><meta name=viewport content=\"width=device-width,initial-scale=1\">"
            "<title>LocalDrop</title><style>body{font:15px -apple-system,system-ui,sans-serif;background:#f5f5f7;color:#1d1d1f;margin:0;padding:32px 16px}"
            "main{max-width:520px;margin:auto}h1{font-size:22px;margin:0 0 4px}p{color:#6e6e73;margin:0 0 20px}"
            ".row{display:flex;justify-content:space-between;align-items:center;gap:12px;background:#fff;border-radius:12px;padding:14px 16px;margin:8px 0;"
            "color:#0071e3;text-decoration:none;box-shadow:0 1px 2px #0001}.row span{overflow-wrap:anywhere}small{color:#86868b;white-space:nowrap}"
            "@media(prefers-color-scheme:dark){body{background:#000;color:#f5f5f7}.row{background:#1c1c1e;color:#2997ff}}</style>"
            "<main><h1>%1</h1><p>%2</p>%3</main>").arg(esc(name()), esc(tr("Shared with LocalDrop. Tap a file to download it.")), rows);
        reply.send(200, page.toUtf8(), "text/html; charset=utf-8");
        return;
    }
    bool ok = false;
    const int i = rest.toInt(&ok);
    if (!ok || i < 0 || i >= m_shareFiles.size()) { reply.send(404, "Not found", "text/plain"); return; }
    const QString fileName = QFileInfo(m_shareFiles[i].first).fileName();
    reply.sendFile(m_shareFiles[i].second, QMimeDatabase().mimeTypeForFile(m_shareFiles[i].second).name().toLatin1(),
                   "attachment; filename*=UTF-8''" + QUrl::toPercentEncoding(fileName));
}

// ---- Who can discover this computer ---------------------------------------------------------------------
int LocalDrop::minutesLeft() const
{
    if (m_mode != QLatin1String("minutes") || !m_until.isValid()) return 0;
    return std::max<qint64>(0, std::ceil(QDateTime::currentDateTimeUtc().secsTo(m_until) / 60.0));
}

void LocalDrop::setMode(const QString &mode)
{
    if (mode != QLatin1String("off") && mode != QLatin1String("minutes") && mode != QLatin1String("everyone")) return;
    m_mode = mode;
    m_settings->setValue(QStringLiteral("LocalDrop/Mode"), mode);
    m_expiry.stop();
    if (mode == QLatin1String("minutes")) {
        m_until = QDateTime::currentDateTimeUtc().addSecs(kVisibleMinutes * 60);
        m_settings->setValue(QStringLiteral("LocalDrop/Until"), m_until);
        m_expiry.start(kVisibleMinutes * 60 * 1000);
    }
    m_settings->sync();
    if (m_started) {
        if (mode == QLatin1String("off")) stopListening();
        else listen();
    }
    multiDropAirDrop();
    Q_EMIT modeChanged();
}

void LocalDrop::expire()
{
    if (m_mode == QLatin1String("minutes")) setMode(QStringLiteral("off"));
}

void LocalDrop::start()
{
    m_started = true;
    openSockets();
    if (m_mode == QLatin1String("minutes")) {
        const qint64 ms = QDateTime::currentDateTimeUtc().msecsTo(m_until);
        if (!m_until.isValid() || ms <= 0) { setMode(QStringLiteral("off")); return; }
        m_expiry.start(int(ms));
    }
    if (m_mode != QLatin1String("off")) listen();
    // A minute's countdown for "Everyone for 10 Minutes".
    auto *tick = new QTimer(this);
    tick->start(30000);
    connect(tick, &QTimer::timeout, this, [this] { if (m_mode == QLatin1String("minutes")) Q_EMIT modeChanged(); });
}

// ---- MultiDrop ------------------------------------------------------------------------------------------
namespace
{
QString tomlString(const QString &s)
{
    QString out = s;
    out.replace(QLatin1Char('\\'), QStringLiteral("\\\\")).replace(QLatin1Char('"'), QStringLiteral("\\\""));
    return QLatin1Char('"') + out + QLatin1Char('"');
}

// The pane's icons: LocalSend's types; Quick Share and AirDrop name theirs.
QString deviceType(const QString &protocol, const QString &type)
{
    if (type == QLatin1String("phone") || type == QLatin1String("tablet") || type == QLatin1String("foldable") || type == QLatin1String("mobile"))
        return QStringLiteral("mobile");
    if (protocol == QLatin1String("airdrop") || type == QLatin1String("apple")) return QStringLiteral("mobile");
    if (type == QLatin1String("laptop")) return QStringLiteral("desktop");
    return type.isEmpty() || type == QLatin1String("unknown") ? QStringLiteral("desktop") : type;
}

QString protocolName(const QString &protocol)
{
    if (protocol == QLatin1String("airdrop")) return QStringLiteral("AirDrop");
    if (protocol == QLatin1String("quickshare")) return QStringLiteral("Quick Share");
    if (protocol == QLatin1String("localsend")) return QStringLiteral("LocalSend");
    return protocol;
}
} // namespace

// MultiDrop reads its settings at start: LocalDrop's own are written to its
// file, and the service restarts when they change. A file someone wrote by
// hand (without Pantry's first line) is left alone.
void LocalDrop::writeMultiDropConfig()
{
    if (QStandardPaths::findExecutable(QStringLiteral("multidropd")).isEmpty()) return;
    const QString path = QStandardPaths::writableLocation(QStandardPaths::GenericConfigLocation) + QStringLiteral("/multidrop/config.toml");
    static const QByteArray mark = "# Written by Pantry (LocalDrop's settings). Remove this line to keep your own.\n";
    QFile old(path);
    QByteArray before;
    if (old.open(QIODevice::ReadOnly)) {
        before = old.readAll();
        old.close();
        if (!before.startsWith(mark)) return;
    }
    QByteArray text = mark;
    text += "alias = " + tomlString(name()).toUtf8() + '\n';
    text += "download_dir = " + tomlString(destination().toLocalFile()).toUtf8() + '\n';
    text += "\n[daemon]\n";
    // Pantry asks (the request shows over the sender in the AirDrop pane).
    text += quickSave() == QLatin1String("everyone") ? "accept = \"all\"\n" : "accept = \"ask\"\n";
    text += "notifications = false\n";
    if (requirePin() && !pin().isEmpty()) text += "\n[localsend]\npin = " + tomlString(pin()).toUtf8() + '\n';
    if (text == before) return;
    QDir().mkpath(QFileInfo(path).absolutePath());
    QSaveFile f(path);
    if (!f.open(QIODevice::WriteOnly)) return;
    f.write(text);
    if (!f.commit()) return;
    if (!before.isEmpty())
        QProcess::startDetached(QStringLiteral("systemctl"), {QStringLiteral("--user"), QStringLiteral("try-restart"), QStringLiteral("mangoos-multidrop.service")});
}

void LocalDrop::multiDropConnected(bool on)
{
    // The other engine's devices go; MultiDrop's (or LocalDrop's own) come.
    for (auto it = m_devices.begin(); it != m_devices.end();) {
        if (it->state.isEmpty() && it.key() != m_in.deviceId) it = m_devices.erase(it);
        else ++it;
    }
    emitDevices();
    if (on) {
        stopListening();
        m_engine = QStringLiteral("multidrop");
        Q_EMIT engineChanged();
        m_md->call("GET", QStringLiteral("/api/status"), {}, [this](int status, const QJsonDocument &doc) {
            if (status == 200) m_mdDownloads = doc.object().value(QStringLiteral("download_dir")).toString();
        });
        // Can this computer do AirDrop (Owly, and a Wi-Fi card it knows)? Then on, if discoverable.
        m_md->call("GET", QStringLiteral("/api/airdrop"), {}, [this](int status, const QJsonDocument &doc) {
            if (status != 200) return;
            const QJsonObject a = doc.object(), setup = a.value(QStringLiteral("setup")).toObject();
            m_airdrop = {{QStringLiteral("state"), a.value(QStringLiteral("state")).toString()},
                         {QStringLiteral("error"), a.value(QStringLiteral("error")).toString()},
                         {QStringLiteral("installed"), setup.value(QStringLiteral("installed")).toBool()},
                         {QStringLiteral("ready"), setup.value(QStringLiteral("ready")).toBool() || a.value(QStringLiteral("ready")).toBool()},
                         {QStringLiteral("say"), setup.value(QStringLiteral("say")).toString()},
                         // false: the card does AirDrop or Wi-Fi, not both (Owly's exclusive mode).
                         {QStringLiteral("keepsWifi"), setup.value(QStringLiteral("keeps_wifi")).toVariant()}};
            Q_EMIT airdropChanged();
            multiDropAirDrop();
        });
        if (m_watching) multiDropRefresh();
        return;
    }
    m_engine = QStringLiteral("ready");
    Q_EMIT engineChanged();
    m_airdrop.clear();
    Q_EMIT airdropChanged();
    // MultiDrop may only be restarting (its settings changed): LocalDrop's own
    // engine takes over only if it stays away, or it would hold LocalSend's port.
    m_mdWaited = false;
    if (m_started && m_mode != QLatin1String("off")) listen();
}

void LocalDrop::multiDropRefresh()
{
    ++m_pendingScans;
    if (m_pendingScans == 1) Q_EMIT scanningChanged();
    m_md->call("GET", QStringLiteral("/api/devices?refresh=1&timeout=4"), {}, [this](int status, const QJsonDocument &doc) {
        if (--m_pendingScans == 0) Q_EMIT scanningChanged();
        if (status != 200) return;
        const QDateTime now = QDateTime::currentDateTimeUtc();
        // MultiDrop hears this computer's own LocalSend announcements: not a device nearby.
        QSet<QString> mine;
        for (const QHostAddress &a : QNetworkInterface::allAddresses()) mine.insert(a.toString());
        for (const QJsonValue &v : doc.array()) {
            const QJsonObject g = v.toObject();
            const QJsonObject t = g.value(QStringLiteral("targets")).toArray().first().toObject();
            const QString name = g.value(QStringLiteral("name")).toString();
            if (name.isEmpty() || t.isEmpty() || mine.contains(t.value(QStringLiteral("address")).toString())) continue;
            const QString id = QStringLiteral("md:") + name.toLower();
            Device &d = m_devices[id];
            d.alias = name;
            d.protocol = t.value(QStringLiteral("protocol")).toString();
            d.model = t.value(QStringLiteral("model")).toString();
            if (d.model.isEmpty()) d.model = protocolName(d.protocol);
            d.type = deviceType(d.protocol, g.value(QStringLiteral("type")).toString());
            d.ip = t.value(QStringLiteral("address")).toString();
            d.fingerprint = t.value(QStringLiteral("key")).toString();
            d.mdTarget = {{QStringLiteral("key"), t.value(QStringLiteral("key"))}};
            d.seen = now;
        }
        emitDevices();
    });
}

void LocalDrop::multiDropSend(const QString &id, const QJsonObject &what)
{
    Device &d = m_devices[id];
    QJsonObject body = what;
    body.insert(QStringLiteral("target"), d.mdTarget);
    d.state = QStringLiteral("waiting");
    d.message = tr("Waiting…");
    d.progress = 0;
    d.mdDone.clear();
    d.total = 0;
    for (const QString &p : std::as_const(d.mdSendPaths)) {
        const QFileInfo fi(p);
        if (fi.isFile()) { d.total += fi.size(); continue; }
        QDirIterator it(p, QDir::Files | QDir::Hidden | QDir::NoSymLinks, QDirIterator::Subdirectories);
        while (it.hasNext()) { it.next(); d.total += it.fileInfo().size(); }
    }
    emitDevices();
    m_md->call("POST", QStringLiteral("/api/send"), body, [this, id](int status, const QJsonDocument &doc) {
        if (!m_devices.contains(id)) return;
        if (status == 200) { m_devices[id].mdJob = doc.object().value(QStringLiteral("job")).toString(); return; }
        finish(id, QStringLiteral("failed"), doc.object().value(QStringLiteral("error")).toString(tr("Couldn't send")));
    });
}

QString LocalDrop::multiDropDevice(const QString &job) const
{
    if (job.isEmpty()) return {};
    for (auto it = m_devices.cbegin(); it != m_devices.cend(); ++it)
        if (it->mdJob == job) return it.key();
    return {};
}

QString LocalDrop::multiDropDeviceByName(const QString &name) const
{
    const QString id = QStringLiteral("md:") + name.toLower();
    return m_devices.contains(id) ? id : QString();
}

void LocalDrop::multiDropEvent(const QJsonObject &item)
{
    const QString event = item.value(QStringLiteral("event")).toString();
    const QString job = item.value(QStringLiteral("job")).toString();

    // ---- AirDrop turning on and off ----
    if (event == QLatin1String("airdrop")) {
        const QJsonObject a = item.value(QStringLiteral("airdrop")).toObject();
        const QString was = m_airdrop.value(QStringLiteral("state")).toString();
        const QString state = a.value(QStringLiteral("state")).toString();
        m_airdrop[QStringLiteral("state")] = state;
        m_airdrop[QStringLiteral("error")] = a.value(QStringLiteral("error")).toString();
        if (state == QLatin1String("on")) m_airdrop[QStringLiteral("ready")] = true;
        Q_EMIT airdropChanged();
        // MultiDrop keeps the radio an hour at most: "Everyone" asks again.
        if (state == QLatin1String("off") && was == QLatin1String("on") && a.value(QStringLiteral("error")).toString().isEmpty()
            && m_mode == QLatin1String("everyone"))
            QTimer::singleShot(2000, this, &LocalDrop::multiDropAirDrop);
        return;
    }

    // ---- Sending (events of a job) ----
    if (!job.isEmpty()) {
        const QString id = multiDropDevice(job);
        if (id.isEmpty()) return;
        Device &d = m_devices[id];
        if (event == QLatin1String("progress")) {
            d.mdDone[item.value(QStringLiteral("file")).toString()] = item.value(QStringLiteral("done")).toInteger();
            qint64 sent = 0;
            for (qint64 n : std::as_const(d.mdDone)) sent += n;
            d.state = QStringLiteral("sending");
            d.message = tr("Sending…");
            d.progress = d.total > 0 ? std::min(1.0, double(sent) / double(d.total)) : 0.0;
            emitDevices();
        } else if (event == QLatin1String("job_done")) {
            d.mdJob.clear();
            finish(id, QStringLiteral("sent"), tr("Sent"));
        } else if (event == QLatin1String("job_failed")) {
            d.mdJob.clear();
            const QString error = item.value(QStringLiteral("error")).toString();
            if (item.value(QStringLiteral("pin_required")).toBool()) {
                d.state = QStringLiteral("pin");
                d.message = tr("PIN required");
                emitDevices();
            } else if (error.contains(QLatin1String("declin"), Qt::CaseInsensitive) || error.contains(QLatin1String("reject"), Qt::CaseInsensitive)) {
                finish(id, QStringLiteral("declined"), tr("Declined"));
            } else {
                finish(id, QStringLiteral("failed"), error.isEmpty() ? tr("Couldn't send") : error);
            }
        } else if (event == QLatin1String("job_cancelled")) {
            d.mdJob.clear();
        }
        return;
    }

    // ---- Receiving ----
    if (event == QLatin1String("offer")) {
        const QJsonObject o = item.value(QStringLiteral("offer")).toObject();
        const QString offer = o.value(QStringLiteral("id")).toString();
        // "No One" can't send here; one request at a time, as LocalDrop's own.
        if (m_mode == QLatin1String("off") || m_in.state == QLatin1String("asking") || m_in.state == QLatin1String("receiving")) {
            m_md->call("POST", QStringLiteral("/api/offers/") + offer, {{QStringLiteral("accept"), false}});
            return;
        }
        Incoming in;
        in.state = QStringLiteral("asking");
        in.mdOffer = offer;
        in.alias = o.value(QStringLiteral("from")).toString();
        in.model = protocolName(o.value(QStringLiteral("protocol")).toString());
        in.deviceId = multiDropDeviceByName(in.alias);
        in.folder = m_mdDownloads.isEmpty() ? destination().toLocalFile() : m_mdDownloads;
        in.size = o.value(QStringLiteral("total_size")).toInteger();
        in.session = offer;
        bool allText = true;
        for (const QJsonValue &v : o.value(QStringLiteral("files")).toArray()) {
            const QJsonObject f = v.toObject();
            InFile file;
            file.id = f.value(QStringLiteral("id")).toString();
            file.name = f.value(QStringLiteral("name")).toString();
            file.size = f.value(QStringLiteral("size")).toInteger();
            const QString text = f.value(QStringLiteral("text")).toString();
            if (text.isEmpty()) allText = false;
            else if (in.text.isEmpty()) in.text = text;
            in.files.insert(file.id, file);
            in.order << file.id;
        }
        in.isText = allText && !in.order.isEmpty();
        m_in = in;
        Q_EMIT showRequested();
        Q_EMIT incomingChanged();
        return;
    }
    const QString offerId = item.value(QStringLiteral("id")).toString();
    const bool ours = !m_in.mdOffer.isEmpty();
    if (event == QLatin1String("offer_accepted") && item.value(QStringLiteral("auto")).toBool()) {
        // Saved without asking (Accept: everyone): show it coming in.
        const QJsonObject o = item.value(QStringLiteral("offer")).toObject();
        Incoming in;
        in.mdOffer = o.value(QStringLiteral("id")).toString();
        in.session = in.mdOffer;
        in.alias = o.value(QStringLiteral("from")).toString();
        in.model = protocolName(o.value(QStringLiteral("protocol")).toString());
        in.deviceId = multiDropDeviceByName(in.alias);
        in.folder = m_mdDownloads.isEmpty() ? destination().toLocalFile() : m_mdDownloads;
        in.size = o.value(QStringLiteral("total_size")).toInteger();
        for (const QJsonValue &v : o.value(QStringLiteral("files")).toArray()) {
            InFile file;
            file.id = v.toObject().value(QStringLiteral("id")).toString();
            file.name = v.toObject().value(QStringLiteral("name")).toString();
            in.files.insert(file.id, file);
            in.order << file.id;
        }
        m_in = in;
        startReceiving();
        return;
    }
    if ((event == QLatin1String("offer_expired") || event == QLatin1String("offer_withdrawn") || event == QLatin1String("offer_rejected"))
        && ours && offerId == m_in.mdOffer && m_in.state == QLatin1String("asking")) {
        endIncoming(QStringLiteral("cancelled"));
        return;
    }
    if (event == QLatin1String("progress") && ours && m_in.state == QLatin1String("receiving")) {
        m_in.mdDone[item.value(QStringLiteral("file")).toString()] = item.value(QStringLiteral("done")).toInteger();
        qint64 got = 0;
        for (qint64 n : std::as_const(m_in.mdDone)) got += n;
        m_in.progress = m_in.size > 0 ? std::min(1.0, double(got) / double(m_in.size)) : 0.0;
        if (m_devices.contains(m_in.deviceId)) { m_devices[m_in.deviceId].progress = m_in.progress; emitDevices(); }
        Q_EMIT incomingChanged();
        return;
    }
    if (event == QLatin1String("file_received")) {
        const QString path = item.value(QStringLiteral("path")).toString();
        if (ours) {
            m_in.mdPaths << path;
            if (m_in.mdPaths.size() == 1) m_in.folder = QFileInfo(path).absolutePath();
            // The names shown are the saved ones.
            for (const QString &id : std::as_const(m_in.order)) {
                InFile &f = m_in.files[id];
                if (f.target.isEmpty() && f.name == item.value(QStringLiteral("file")).toString()) { f.target = path; break; }
            }
        }
        if (saveHistory())
            addHistory({{QStringLiteral("kind"), QStringLiteral("file")}, {QStringLiteral("name"), QFileInfo(path).fileName()},
                        {QStringLiteral("path"), path}, {QStringLiteral("size"), QFileInfo(path).size()},
                        {QStringLiteral("from"), item.value(QStringLiteral("from")).toString()},
                        {QStringLiteral("time"), QDateTime::currentDateTime().toString(Qt::ISODate)}});
        return;
    }
    if (event == QLatin1String("message")) {
        // A text (Quick Share sends one this way): shown as LocalDrop's are.
        const QString text = item.value(QStringLiteral("text")).toString();
        if (ours && m_in.state == QLatin1String("asking")) return;     // already shown in the request
        if (m_in.state == QLatin1String("receiving") || m_in.state == QLatin1String("asking")) return;
        Incoming in;
        in.state = QStringLiteral("done");
        in.isText = true;
        in.text = text;
        in.alias = item.value(QStringLiteral("from")).toString();
        in.deviceId = multiDropDeviceByName(in.alias);
        in.session = QUuid::createUuid().toString();
        m_in = in;
        if (saveHistory())
            addHistory({{QStringLiteral("kind"), QStringLiteral("text")}, {QStringLiteral("name"), text.left(200)},
                        {QStringLiteral("from"), in.alias}, {QStringLiteral("time"), QDateTime::currentDateTime().toString(Qt::ISODate)}});
        Q_EMIT showRequested();
        Q_EMIT incomingChanged();
        return;
    }
    if (event == QLatin1String("session_done") && ours && m_in.state == QLatin1String("receiving")) {
        m_in.state = QStringLiteral("done");
        m_in.progress = 1.0;
        if (m_devices.contains(m_in.deviceId)) finish(m_in.deviceId, QStringLiteral("received"), tr("Received"));
        Q_EMIT incomingChanged();
        QTimer::singleShot(12000, this, [this, s = m_in.session] { if (m_in.session == s && m_in.state == QLatin1String("done")) dismissIncoming(); });
        return;
    }
    if ((event == QLatin1String("failed") || event == QLatin1String("cancelled") || event == QLatin1String("rejected"))
        && ours && m_in.state == QLatin1String("receiving")) {
        endIncoming(event == QLatin1String("cancelled") ? QStringLiteral("cancelled") : QStringLiteral("failed"),
                    item.value(QStringLiteral("error")).toString());
    }
}

void LocalDrop::multiDropAirDrop()
{
    if (!viaMultiDrop()) return;
    const QString state = m_airdrop.value(QStringLiteral("state")).toString();
    const bool on = state == QLatin1String("on") || state == QLatin1String("starting");
    if (m_mode == QLatin1String("off") || (wifiOrAirDrop() && !m_watching)) {
        if (on) m_md->call("POST", QStringLiteral("/api/airdrop"), {{QStringLiteral("on"), false}});
        return;
    }
    // Only where it can work: a Wi-Fi card Owly knows. Elsewhere the pane says why.
    if (on || !m_airdrop.value(QStringLiteral("ready")).toBool()) return;
    const int minutes = m_mode == QLatin1String("minutes") ? std::max(1, minutesLeft()) : 60;
    m_md->call("POST", QStringLiteral("/api/airdrop"), {{QStringLiteral("on"), true}, {QStringLiteral("minutes"), std::min(minutes, 60)}},
               [this](int status, const QJsonDocument &doc) {
        if (status == 200 || status == 0) return;
        m_airdrop[QStringLiteral("state")] = QStringLiteral("off");
        m_airdrop[QStringLiteral("error")] = doc.object().value(QStringLiteral("error")).toString();
        Q_EMIT airdropChanged();
    });
}
