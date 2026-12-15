// SPDX-License-Identifier: GPL-3.0-or-later
#include "localdrop.h"

#include <QCryptographicHash>
#include <QDir>
#include <QDirIterator>
#include <QFile>
#include <QFileInfo>
#include <QHostInfo>
#include <QJsonArray>
#include <QJsonDocument>
#include <QMimeDatabase>
#include <QNetworkAccessManager>
#include <QNetworkDatagram>
#include <QNetworkInterface>
#include <QNetworkReply>
#include <QProcess>
#include <QSslCertificate>
#include <QSslConfiguration>
#include <QSslKey>
#include <QStandardPaths>
#include <QUdpSocket>
#include <QUrlQuery>
#include <QUuid>

#include <cmath>

namespace
{
const auto kApp = QStringLiteral("org.localsend.localsend_app");
const QHostAddress kGroup(QStringLiteral("224.0.0.167"));
constexpr quint16 kPort = 53317;
constexpr int kVisibleMinutes = 10;

QString prefsPath()
{
    return QDir::homePath() + QStringLiteral("/.var/app/org.localsend.localsend_app/data/org.localsend.localsend_app/shared_preferences.json");
}
} // namespace

LocalDrop::LocalDrop(QSettings *settings, QObject *parent)
    : QObject(parent)
    , m_settings(settings)
    , m_net(new QNetworkAccessManager(this))
{
    m_mode = m_settings->value(QStringLiteral("LocalDrop/Mode"), QStringLiteral("everyone")).toString();
    m_until = m_settings->value(QStringLiteral("LocalDrop/Until")).toDateTime();
    m_engine = localSendInstalled() ? QStringLiteral("ready") : QStringLiteral("missing");
    loadIdentity();

    // Hear LocalSend devices announce themselves (multicast, shared with the
    // LocalSend app, which listens on the same group).
    m_udp = new QUdpSocket(this);
    if (m_udp->bind(QHostAddress::AnyIPv4, kPort, QUdpSocket::ShareAddress | QUdpSocket::ReuseAddressHint)) {
        for (const QNetworkInterface &iface : QNetworkInterface::allInterfaces()) {
            const auto f = iface.flags();
            if ((f & QNetworkInterface::IsUp) && (f & QNetworkInterface::CanMulticast) && !(f & QNetworkInterface::IsLoopBack))
                m_udp->joinMulticastGroup(kGroup, iface);
        }
        connect(m_udp, &QUdpSocket::readyRead, this, &LocalDrop::readMulticast);
    }

    m_scanTimer.setInterval(8000);
    connect(&m_scanTimer, &QTimer::timeout, this, [this] { prune(); scan(); });
    m_expiry.setSingleShot(true);
    connect(&m_expiry, &QTimer::timeout, this, &LocalDrop::expire);
    // Progress arrives often: tell QML at most ten times a second.
    m_emitTimer.setSingleShot(true);
    m_emitTimer.setInterval(100);
    connect(&m_emitTimer, &QTimer::timeout, this, &LocalDrop::devicesChanged);
}

LocalDrop::~LocalDrop() = default;

// ---- Identity: this computer's LocalSend ----------------------------------------------------------
void LocalDrop::loadIdentity()
{
    QFile f(prefsPath());
    QJsonObject p;
    if (f.open(QIODevice::ReadOnly))
        p = QJsonDocument::fromJson(f.readAll()).object();
    m_alias = p.value(QStringLiteral("flutter.ls_alias")).toString();
    if (m_alias.isEmpty())
        m_alias = QHostInfo::localHostName();
    QJsonValue ctx = p.value(QStringLiteral("flutter.ls_security_context"));
    const QJsonObject security = ctx.isString() ? QJsonDocument::fromJson(ctx.toString().toUtf8()).object() : ctx.toObject();
    m_fingerprint = security.value(QStringLiteral("certificateHash")).toString();
    m_ssl = QSslConfiguration::defaultConfiguration();
    m_ssl.setPeerVerifyMode(QSslSocket::QueryPeer);  // self-signed: checked against the fingerprint instead
    const QSslCertificate cert(security.value(QStringLiteral("certificate")).toString().toLatin1());
    QSslKey key(security.value(QStringLiteral("privateKey")).toString().toLatin1(), QSsl::Rsa);
    if (key.isNull()) key = QSslKey(security.value(QStringLiteral("privateKey")).toString().toLatin1(), QSsl::Ec);
    if (!cert.isNull() && !key.isNull()) { m_ssl.setLocalCertificate(cert); m_ssl.setPrivateKey(key); }
    if (m_fingerprint.isEmpty()) {
        m_fingerprint = m_settings->value(QStringLiteral("LocalDrop/Fingerprint")).toString();
        if (m_fingerprint.isEmpty()) {
            m_fingerprint = QUuid::createUuid().toString(QUuid::WithoutBraces);
            m_settings->setValue(QStringLiteral("LocalDrop/Fingerprint"), m_fingerprint);
        }
    }
    m_port = p.value(QStringLiteral("flutter.ls_port")).toInt(kPort);
    m_https = p.value(QStringLiteral("flutter.ls_https")).toBool(true);
    const QString model = p.value(QStringLiteral("flutter.ls_device_model")).toString();
    if (!model.isEmpty()) m_model = model;
    const QString type = p.value(QStringLiteral("flutter.ls_device_type")).toString();
    if (!type.isEmpty()) m_type = type;
}

QJsonObject LocalDrop::info(bool announce) const
{
    QJsonObject o{{QStringLiteral("alias"), m_alias}, {QStringLiteral("version"), QStringLiteral("2.1")},
                  {QStringLiteral("deviceModel"), m_model}, {QStringLiteral("deviceType"), m_type},
                  {QStringLiteral("fingerprint"), m_fingerprint}, {QStringLiteral("port"), m_port},
                  {QStringLiteral("protocol"), m_https ? QStringLiteral("https") : QStringLiteral("http")},
                  {QStringLiteral("download"), false}};
    if (announce) o.insert(QStringLiteral("announce"), true);
    return o;
}

// ---- Finding devices ------------------------------------------------------------------------------
void LocalDrop::readMulticast()
{
    while (m_udp->hasPendingDatagrams()) {
        const QNetworkDatagram d = m_udp->receiveDatagram();
        const QJsonObject o = QJsonDocument::fromJson(d.data()).object();
        if (o.isEmpty() || o.value(QStringLiteral("fingerprint")).toString() == m_fingerprint)
            continue;
        QHostAddress from = d.senderAddress();
        bool ok = false;
        const quint32 v4 = from.toIPv4Address(&ok);
        if (ok) from = QHostAddress(v4);
        found(from.toString(), o);
    }
}

void LocalDrop::announce()
{
    // Only while this computer can be discovered: announcing tells others we're here.
    if (m_mode == QLatin1String("off") || !m_udp) return;
    m_udp->writeDatagram(QJsonDocument(info(true)).toJson(QJsonDocument::Compact), kGroup, kPort);
}

void LocalDrop::scan()
{
    loadIdentity();
    announce();
    // Ask every address on this computer's networks (a /24 around each of its
    // addresses) for its LocalSend info. GET /info is read-only: it doesn't
    // make this computer show up on theirs.
    QSet<QString> mine;
    QList<QHostAddress> targets;
    for (const QNetworkInterface &iface : QNetworkInterface::allInterfaces()) {
        if (!(iface.flags() & QNetworkInterface::IsUp) || (iface.flags() & QNetworkInterface::IsLoopBack)) continue;
        const QString name = iface.name();
        if (name.startsWith(QLatin1String("docker")) || name.startsWith(QLatin1String("virbr")) || name.startsWith(QLatin1String("veth"))
            || name.startsWith(QLatin1String("podman")) || name.startsWith(QLatin1String("tailscale")))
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
        if (mine.contains(ip)) continue;
        QNetworkRequest req = request(QUrl(QStringLiteral("https://%1:%2/api/localsend/v2/info").arg(ip).arg(kPort)));
        req.setTransferTimeout(1500);
        QNetworkReply *reply = m_net->get(req);
        connect(reply, &QNetworkReply::sslErrors, reply, [reply] { reply->ignoreSslErrors(); });
        if (m_pendingScans++ == 0) Q_EMIT scanningChanged();
        connect(reply, &QNetworkReply::finished, this, [this, reply, ip] {
            reply->deleteLater();
            if (reply->error() == QNetworkReply::NoError) {
                QJsonObject o = QJsonDocument::fromJson(reply->readAll()).object();
                // The certificate must be the one the device's fingerprint names.
                const QString cert = QString::fromLatin1(reply->sslConfiguration().peerCertificate().digest(QCryptographicHash::Sha256).toHex()).toUpper();
                if (!o.isEmpty() && o.value(QStringLiteral("fingerprint")).toString().toUpper() == cert && cert != m_fingerprint.toUpper()) {
                    o.insert(QStringLiteral("port"), int(kPort));
                    o.insert(QStringLiteral("protocol"), QStringLiteral("https"));
                    found(ip, o);
                }
            }
            if (--m_pendingScans == 0) Q_EMIT scanningChanged();
        });
    }
}

void LocalDrop::found(const QString &ip, const QJsonObject &o)
{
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
    d.fingerprint = o.value(QStringLiteral("fingerprint")).toString();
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
        if (it->seen < old && it->state.isEmpty()) { it = m_devices.erase(it); changed = true; }
        else ++it;
    }
    if (changed) emitDevices();
}

void LocalDrop::setWatching(bool watching)
{
    if (m_watching == watching) return;
    m_watching = watching;
    if (watching) { scan(); m_scanTimer.start(); }
    else m_scanTimer.stop();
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
                           {QStringLiteral("state"), d->state}, {QStringLiteral("progress"), d->progress},
                           {QStringLiteral("message"), d->message}};
    return out;
}

void LocalDrop::emitDevices()
{
    if (!m_emitTimer.isActive()) m_emitTimer.start();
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
    const QString cert = QString::fromLatin1(reply->sslConfiguration().peerCertificate().digest(QCryptographicHash::Sha256).toHex());
    return cert.compare(d.fingerprint, Qt::CaseInsensitive) == 0;
}

void LocalDrop::send(const QString &id, const QVariantList &urls)
{
    if (!m_devices.contains(id)) return;
    Device &d = m_devices[id];
    if (d.reply) return;
    loadIdentity();
    // Files and folders (a folder's files keep their place inside it).
    QJsonObject files;
    QHash<QString, QString> paths;
    qint64 total = 0;
    QMimeDatabase mimes;
    auto add = [&](const QString &path, const QString &name) {
        const QFileInfo fi(path);
        const QString fid = QUuid::createUuid().toString(QUuid::WithoutBraces);
        files.insert(fid, QJsonObject{{QStringLiteral("id"), fid}, {QStringLiteral("fileName"), name},
                                      {QStringLiteral("size"), fi.size()},
                                      {QStringLiteral("fileType"), mimes.mimeTypeForFile(fi).name()}});
        paths.insert(fid, path);
        total += fi.size();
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
    if (files.isEmpty()) return;

    QJsonObject body{{QStringLiteral("info"), info(false)}, {QStringLiteral("files"), files}};
    QNetworkRequest req = request(api(d, QStringLiteral("prepare-upload")));
    req.setHeader(QNetworkRequest::ContentTypeHeader, QStringLiteral("application/json"));
    d.state = QStringLiteral("waiting");
    d.message = tr("Waiting…");
    d.progress = 0;
    d.total = total;
    d.done = 0;
    d.queue.clear();
    d.tokens.clear();
    d.session.clear();
    QNetworkReply *reply = m_net->post(req, QJsonDocument(body).toJson(QJsonDocument::Compact));
    d.reply = reply;
    connect(reply, &QNetworkReply::sslErrors, reply, [reply] { reply->ignoreSslErrors(); });
    connect(reply, &QNetworkReply::finished, this, [this, reply, id, paths] {
        reply->deleteLater();
        if (!m_devices.contains(id)) return;
        Device &d = m_devices[id];
        d.reply = nullptr;
        if (reply->error() == QNetworkReply::OperationCanceledError && d.state.isEmpty()) return;  // cancelled
        if (!trusted(d, reply)) { finish(id, QStringLiteral("failed"), tr("Couldn't verify this device")); return; }
        const int status = reply->attribute(QNetworkRequest::HttpStatusCodeAttribute).toInt();
        if (status == 204) { finish(id, QStringLiteral("sent"), tr("Sent")); return; }
        if (status == 403) { finish(id, QStringLiteral("declined"), tr("Declined")); return; }
        if (status == 401) { finish(id, QStringLiteral("failed"), tr("Needs a PIN")); return; }
        if (status == 409) { finish(id, QStringLiteral("failed"), tr("Busy")); return; }
        if (status != 200) { finish(id, QStringLiteral("failed"), tr("Couldn't send")); return; }
        const QJsonObject o = QJsonDocument::fromJson(reply->readAll()).object();
        d.session = o.value(QStringLiteral("sessionId")).toString();
        const QJsonObject tokens = o.value(QStringLiteral("files")).toObject();
        for (auto it = tokens.begin(); it != tokens.end(); ++it) {
            d.tokens.insert(it.key(), it.value().toString());
            d.queue << qMakePair(it.key(), paths.value(it.key()));
        }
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
    const auto [fid, path] = d.queue.takeFirst();
    auto *file = new QFile(path);
    if (!file->open(QIODevice::ReadOnly)) { delete file; uploadNext(id); return; }
    QUrl url = api(d, QStringLiteral("upload"));
    QUrlQuery q;
    q.addQueryItem(QStringLiteral("sessionId"), d.session);
    q.addQueryItem(QStringLiteral("fileId"), fid);
    q.addQueryItem(QStringLiteral("token"), d.tokens.value(fid));
    url.setQuery(q);
    QNetworkRequest req = request(url);
    req.setHeader(QNetworkRequest::ContentTypeHeader, QStringLiteral("application/octet-stream"));
    req.setHeader(QNetworkRequest::ContentLengthHeader, file->size());
    QNetworkReply *reply = m_net->post(req, file);
    file->setParent(reply);
    d.reply = reply;
    const qint64 size = file->size();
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
    d.progress = state == QLatin1String("sent") ? 1.0 : d.progress;
    d.queue.clear();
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
    const QString session = d.session;
    d.state.clear();
    d.message.clear();
    d.progress = 0;
    d.queue.clear();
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

// ---- Visibility: LocalSend's receiver running or not ----------------------------------------------
bool LocalDrop::localSendInstalled() const
{
    return QFileInfo::exists(QStringLiteral("/var/lib/flatpak/app/") + kApp)
        || QFileInfo::exists(QDir::homePath() + QStringLiteral("/.local/share/flatpak/app/") + kApp);
}

bool LocalDrop::localSendRunning() const
{
    QProcess ps;
    ps.start(QStringLiteral("flatpak"), {QStringLiteral("ps"), QStringLiteral("--columns=application")});
    ps.waitForFinished(3000);
    return QString::fromUtf8(ps.readAllStandardOutput()).split(QLatin1Char('\n')).contains(kApp);
}

void LocalDrop::prepareLocalSend()
{
    // Starred devices (LocalSend's favorites) save without asking, once: the
    // user can change it in LocalSend. Only while LocalSend isn't running.
    // Added as text: rewriting the file through QJsonDocument would turn
    // LocalSend's decimals (600.0) into integers, which it can't read.
    QFile f(prefsPath());
    if (!f.open(QIODevice::ReadOnly)) return;
    QByteArray text = f.readAll();
    f.close();
    const QJsonObject p = QJsonDocument::fromJson(text).object();
    if (p.isEmpty() || p.contains(QStringLiteral("flutter.ls_quick_save_from_favorites"))) return;
    const qsizetype brace = text.lastIndexOf('}');
    if (brace < 0) return;
    text.insert(brace, QByteArrayLiteral(",\"flutter.ls_quick_save_from_favorites\":true"));
    if (QJsonDocument::fromJson(text).object().isEmpty()) return;
    if (f.open(QIODevice::WriteOnly | QIODevice::Truncate))
        f.write(text);
}

void LocalDrop::startLocalSend()
{
    if (!localSendInstalled()) { installEngine(); return; }
    if (localSendRunning()) return;
    prepareLocalSend();
    QProcess ls;
    ls.setProgram(QStringLiteral("flatpak"));
    // No menu bar icon: LocalDrop's Control Center tile is its menu. Without
    // the tray service LocalSend makes none (it runs on Wayland, so there's no
    // X11 tray fallback either); receiving works as before.
    ls.setArguments({QStringLiteral("run"), QStringLiteral("--no-talk-name=org.kde.StatusNotifierWatcher"), kApp, QStringLiteral("--hidden")});
    ls.setStandardOutputFile(QProcess::nullDevice());
    ls.setStandardErrorFile(QProcess::nullDevice());
    ls.startDetached();
}

void LocalDrop::stopLocalSend()
{
    if (localSendRunning())
        QProcess::startDetached(QStringLiteral("flatpak"), {QStringLiteral("kill"), kApp});
}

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
    if (mode == QLatin1String("off")) stopLocalSend();
    else { startLocalSend(); announce(); }
    Q_EMIT modeChanged();
}

void LocalDrop::expire()
{
    if (m_mode == QLatin1String("minutes")) setMode(QStringLiteral("off"));
}

void LocalDrop::applyAtLogin()
{
    if (m_mode == QLatin1String("minutes")) {
        const qint64 ms = QDateTime::currentDateTimeUtc().msecsTo(m_until);
        if (!m_until.isValid() || ms <= 0) { setMode(QStringLiteral("off")); return; }
        m_expiry.start(int(ms));
    }
    if (m_mode == QLatin1String("off")) stopLocalSend();
    else startLocalSend();
    // A minute's countdown for "Everyone for 10 Minutes".
    auto *tick = new QTimer(this);
    tick->start(30000);
    connect(tick, &QTimer::timeout, this, [this] { if (m_mode == QLatin1String("minutes")) Q_EMIT modeChanged(); });
}

void LocalDrop::installEngine()
{
    if (m_engine == QLatin1String("installing")) return;
    m_engine = QStringLiteral("installing");
    Q_EMIT engineChanged();
    // For this user: no password needed. Flathub keeps it up to date.
    auto *p = new QProcess(this);
    p->start(QStringLiteral("sh"), {QStringLiteral("-c"),
        QStringLiteral("flatpak remote-add --user --if-not-exists flathub https://dl.flathub.org/repo/flathub.flatpakrepo "
                       "&& flatpak install --user --noninteractive -y flathub ") + kApp});
    connect(p, &QProcess::finished, this, [this, p](int code) {
        p->deleteLater();
        m_engine = code == 0 && localSendInstalled() ? QStringLiteral("ready") : QStringLiteral("failed");
        Q_EMIT engineChanged();
        if (m_engine == QLatin1String("ready") && m_mode != QLatin1String("off")) startLocalSend();
    });
}
