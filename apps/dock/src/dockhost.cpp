// SPDX-License-Identifier: GPL-3.0-or-later
#include "dockhost.h"
#include "../../common/themesound.h"
#include <KConfig>
#include <KConfigGroup>
#include <QHash>

#include <QDesktopServices>
#include <QPalette>
#include <QDBusConnection>
#include <QDBusMessage>
#include <QDBusPendingCall>
#include <KApplicationTrader>
#include <KIO/ApplicationLauncherJob>
#include <KService>
#include <KSycoca>
#include <QProcess>
#include <QDir>
#include <QClipboard>
#include <QGuiApplication>
#include <QMimeData>
#include <QMimeDatabase>
#include <QDateTime>
#include <QDirIterator>
#include <QJsonArray>
#include <QJsonDocument>
#include <QJsonObject>
#include <QImage>
#include <QtMath>
#include <QFile>
#include <QSettings>
#include <QFileInfo>
#include <QRegularExpression>
#include <QStandardPaths>
#include <QTextStream>
#include <QUrl>

namespace
{
QString appearanceState()
{
    return QStandardPaths::writableLocation(QStandardPaths::GenericStateLocation) + QStringLiteral("/mac-tahoe-liquid-kde/appearance.json");
}
} // namespace

bool DockHost::darkAppearance() const
{
    QFile file(appearanceState());
    if (file.open(QIODevice::ReadOnly)) {
        const QString applied = QJsonDocument::fromJson(file.readAll()).object().value(QStringLiteral("applied")).toString();
        if (!applied.isEmpty())
            return applied != QLatin1String("light");
    }
    return QGuiApplication::palette().color(QPalette::Window).lightness() < 128;
}

void DockHost::reloadIconTheme()
{
    // kdeglobals as KDE reads it: the user's own, then the look-and-feel
    // defaults, then the image's.
    const QString config = QStandardPaths::writableLocation(QStandardPaths::GenericConfigLocation);
    QString theme;
    for (const QString &file : {config + QStringLiteral("/kdeglobals"), config + QStringLiteral("/kdedefaults/kdeglobals"),
                                QStringLiteral("/etc/xdg/kdeglobals")}) {
        theme = QSettings(file, QSettings::IniFormat).value(QStringLiteral("Icons/Theme")).toString();
        if (!theme.isEmpty())
            break;
    }
    if (!theme.isEmpty() && theme != QIcon::themeName())
        QIcon::setThemeName(theme);
    m_squircleCache.clear();
    ++m_iconRevision;
    Q_EMIT iconThemeChanged();
}

DockHost::DockHost(QObject *parent)
    : QObject(parent)
    , m_settings(QStandardPaths::writableLocation(QStandardPaths::ConfigLocation) + QStringLiteral("/mangoosrc"),
                 QSettings::IniFormat)
{
    // Follow light/dark as it changes (the state file is replaced on each switch).
    const QString stateDir = QFileInfo(appearanceState()).absolutePath();
    QDir().mkpath(stateDir);
    m_appearanceWatcher.addPath(stateDir);
    connect(&m_appearanceWatcher, &QFileSystemWatcher::directoryChanged, this, [this] { Q_EMIT appearanceChanged(); });
    // KDE announces a new icon theme on /KIconLoader. The Dock always runs,
    // so it switches theme itself (Qt only reads it at start).
    QDBusConnection::sessionBus().connect(QString(), QStringLiteral("/KIconLoader"), QStringLiteral("org.kde.KIconLoader"),
                                          QStringLiteral("iconChanged"), this, SLOT(reloadIconTheme()));
    m_trashDir = QStandardPaths::writableLocation(QStandardPaths::GenericDataLocation) + QStringLiteral("/Trash/info");
    QDir().mkpath(m_trashDir);
    m_trashWatcher.addPath(m_trashDir);
    // And KIO's own note on every Trash (a USB stick's included: what's
    // deleted from one goes to its own Trash, not this folder) (2026-12-30).
    m_trashState = QStandardPaths::writableLocation(QStandardPaths::GenericConfigLocation) + QStringLiteral("/trashrc");
    if (QFile::exists(m_trashState))
        m_trashWatcher.addPath(m_trashState);
    else   // until KIO first writes it
        m_trashWatcher.addPath(QStandardPaths::writableLocation(QStandardPaths::GenericConfigLocation));
    connect(&m_trashWatcher, &QFileSystemWatcher::directoryChanged, this, &DockHost::updateTrash);
    connect(&m_trashWatcher, &QFileSystemWatcher::fileChanged, this, &DockHost::updateTrash);
    updateTrash();

    m_downloadsWatcher.addPath(QStandardPaths::writableLocation(QStandardPaths::DownloadLocation));
    connect(&m_downloadsWatcher, &QFileSystemWatcher::directoryChanged, this, &DockHost::downloadsChanged);

    m_settingsPath = m_settings.fileName();
    if (!QFile::exists(m_settingsPath)) {
        m_settings.setValue(QStringLiteral("Dock/IconSize"), 48);
        m_settings.sync();
    }
    connect(KSycoca::self(), &KSycoca::databaseChanged, this, &DockHost::launchersChanged);
    m_settingsWatcher.addPath(m_settingsPath);
    connect(&m_settingsWatcher, &QFileSystemWatcher::fileChanged, this, [this] {
        // Saving replaces the file, which drops the watch; watch it again.
        if (!m_settingsWatcher.files().contains(m_settingsPath) && QFile::exists(m_settingsPath))
            m_settingsWatcher.addPath(m_settingsPath);
        m_settings.sync();
        Q_EMIT settingsChanged();
    });
}

QVariant DockHost::value(const QString &key, const QVariant &fallback) const
{
    return m_settings.value(QStringLiteral("Dock/") + key, fallback);
}

void DockHost::setValue(const QString &key, const QVariant &value)
{
    m_settings.setValue(QStringLiteral("Dock/") + key, value);
    m_settings.sync();
}

// The Dock's apps live in their own file, written only by the Dock: Qt and
// KConfig quote lists differently, and System Settings edits mangoosrc.
static QString launchersPath()
{
    return QStandardPaths::writableLocation(QStandardPaths::GenericDataLocation) + QStringLiteral("/mangoos/dock-apps");
}

// Pantry and Launchpad always come first in the Dock, in that order, and
// can't be removed or moved (as on macOS). Everything after is the user's.
static const QStringList RequiredLaunchers = {QStringLiteral("preferred://filemanager"),
                                              QStringLiteral("applications:org.mangoos.Launchpad.desktop")};
static QStringList withRequired(const QStringList &list)
{
    static const QRegularExpression required(QStringLiteral(
        "^preferred://filemanager|org\\.mangoos\\.(Pantry|Launchpad)\\.desktop|org\\.kde\\.mac-tahoe-liquid-kde\\.apps\\.desktop"));
    QStringList out = RequiredLaunchers;
    for (const QString &launcher : list)
        if (!required.match(launcher).hasMatch() && !out.contains(launcher))
            out << launcher;
    return out;
}

static QStringList readLauncherFile(const QString &path)
{
    QFile file(path);
    QStringList list;
    if (file.open(QIODevice::ReadOnly | QIODevice::Text)) {
        QTextStream in(&file);
        while (!in.atEnd()) {
            const QString line = in.readLine().trimmed();
            if (!line.isEmpty() && !line.startsWith(QLatin1Char('#')))
                list << line;
        }
    }
    return list;
}

// Apps that aren't installed (yet: Flatpaks arrive after the first boot) are
// left out instead of showing as blank icons; they appear once installed.
static bool launcherAvailable(const QString &launcher)
{
    if (!launcher.startsWith(QLatin1String("applications:")))
        return true;
    return !QStandardPaths::locate(QStandardPaths::ApplicationsLocation, launcher.mid(13)).isEmpty();
}

QStringList DockHost::launchers() const
{
    // The user's own Dock, else one carried over from Tahoe's Plasma dock,
    // else MangoOS's default Dock (/usr/share/mangoos/dock-apps.default).
    QStringList list = readLauncherFile(launchersPath());
    if (list.isEmpty())
        list = plasmaLaunchers();
    if (list.isEmpty())
        list = readLauncherFile(QStandardPaths::locate(QStandardPaths::GenericDataLocation,
                                                       QStringLiteral("mangoos/dock-apps.default")));
    QStringList shown;
    for (const QString &launcher : withRequired(list))
        if (launcherAvailable(launcher))
            shown << launcher;
    return shown;
}

void DockHost::setLaunchers(const QStringList &launchers)
{
    QDir().mkpath(QFileInfo(launchersPath()).absolutePath());
    // The Dock only shows installed apps: pins for apps not installed yet
    // (a Flatpak still downloading) keep their place, after the pin before them.
    QStringList list = withRequired(launchers);
    const QStringList stored = readLauncherFile(launchersPath());
    for (int i = 0; i < stored.size(); ++i) {
        const QString &pin = stored.at(i);
        if (launcherAvailable(pin) || list.contains(pin)) continue;
        int at = list.size();
        for (int j = i - 1; j >= 0; --j) {
            const int k = list.indexOf(stored.at(j));
            if (k >= 0) { at = k + 1; break; }
        }
        list.insert(at, pin);
    }
    QFile file(launchersPath());
    if (!file.open(QIODevice::WriteOnly | QIODevice::Text | QIODevice::Truncate))
        return;
    QTextStream out(&file);
    for (const QString &launcher : std::as_const(list))
        out << launcher << '\n';
}

QStringList DockHost::plasmaLaunchers() const
{
    // The first task manager in Plasma's applet config holding launchers.
    QFile file(QStandardPaths::writableLocation(QStandardPaths::ConfigLocation)
               + QStringLiteral("/plasma-org.kde.plasma.desktop-appletsrc"));
    if (!file.open(QIODevice::ReadOnly | QIODevice::Text))
        return {};
    QTextStream in(&file);
    while (!in.atEnd()) {
        const QString line = in.readLine();
        if (line.startsWith(QLatin1String("launchers="))) {
            const QString value = line.mid(10).trimmed();
            if (!value.isEmpty())
                return value.split(QLatin1Char(','), Qt::SkipEmptyParts);
        }
    }
    return {};
}

void DockHost::openUrl(const QString &url) const
{
    QDesktopServices::openUrl(QUrl(url));
}

QString DockHost::downloadsUrl() const
{
    return QUrl::fromLocalFile(QStandardPaths::writableLocation(QStandardPaths::DownloadLocation)).toString();
}

void DockHost::moveToTrash(const QStringList &urls) const
{
    if (urls.isEmpty())
        return;
    playSound(QStringLiteral("mangoos-dock-drag-to-trash"));
    QStringList args{QStringLiteral("move")};
    args += urls;
    args << QStringLiteral("trash:/");
    QProcess::startDetached(QStringLiteral("kioclient"), args);
}

void DockHost::emptyTrash() const
{
    // Only reached from the Dock's "Empty Trash" confirmation.
    QProcess::startDetached(QStringLiteral("ktrash6"), {QStringLiteral("--empty")});
    const QString sound = QStandardPaths::locate(QStandardPaths::GenericDataLocation, QStringLiteral("sounds/MangoOS/stereo/trash-empty.oga"));
    if (!sound.isEmpty()) QProcess::startDetached(QStringLiteral("pw-play"), {sound});
}

void DockHost::updateTrash()
{
    // KIO saves its note by replacing the file, which drops the watch.
    if (QFile::exists(m_trashState) && !m_trashWatcher.files().contains(m_trashState)) {
        m_trashWatcher.addPath(m_trashState);
        m_trashWatcher.removePath(QStandardPaths::writableLocation(QStandardPaths::GenericConfigLocation));
    }
    const KConfig state(m_trashState, KConfig::SimpleConfig);
    const bool kioFull = !KConfigGroup(&state, QStringLiteral("Status")).readEntry("Empty", true);
    const bool full = kioFull || !QDir(m_trashDir).entryList({QStringLiteral("*.trashinfo")}, QDir::Files).isEmpty();
    if (full != m_trashFull) {
        m_trashFull = full;
        Q_EMIT trashChanged();
    }
}

double DockHost::squircleScale(const QVariant &value)
{
    QIcon icon;
    if (value.canConvert<QIcon>())
        icon = value.value<QIcon>();
    if (icon.isNull() && value.typeId() == QMetaType::QString)
        icon = QIcon::fromTheme(value.toString());
    if (icon.isNull())
        return 1.0;
    const QString key = icon.name().isEmpty() ? QString::number(icon.cacheKey()) : icon.name();
    if (const auto it = m_squircleCache.constFind(key); it != m_squircleCache.constEnd())
        return *it;

    constexpr int size = 256;
    const QImage image = icon.pixmap(size, size).toImage().convertToFormat(QImage::Format_ARGB32)
                             .scaled(size, size, Qt::KeepAspectRatio, Qt::SmoothTransformation);
    // The opaque body, wherever the theme placed it in its canvas.
    int left = size, right = -1, top = size, bottom = -1;
    for (int y = 0; y < image.height(); ++y) {
        const QRgb *line = reinterpret_cast<const QRgb *>(image.constScanLine(y));
        for (int x = 0; x < image.width(); ++x) {
            if (qAlpha(line[x]) > 64) {
                left = std::min(left, x); right = std::max(right, x);
                top = std::min(top, y); bottom = std::max(bottom, y);
            }
        }
    }
    double result = 0.0;
    double in = 0, out = 0;
    const double bodyW = right - left + 1, bodyH = bottom - top + 1;
    if (right >= 0 && std::abs(bodyW - bodyH) <= bodyW * 0.04 && bodyW > size * 0.5) {
        // A squircle body: opaque just inside a ~23% rounded square, clear
        // just outside its corners.
        const double body = (bodyW + bodyH) / 2.0, half = body / 2.0;
        const double cx = left + bodyW / 2.0, cy = top + bodyH / 2.0, radius = body * 0.23;
        double inside = 0, insideCount = 0, outside = 0, outsideCount = 0;
        for (int y = 0; y < image.height(); ++y) {
            const QRgb *line = reinterpret_cast<const QRgb *>(image.constScanLine(y));
            for (int x = 0; x < image.width(); ++x) {
                const double qx = std::abs(x + 0.5 - cx) - (half - radius);
                const double qy = std::abs(y + 0.5 - cy) - (half - radius);
                if (qx < 0 || qy < 0) continue; // only the four corners decide
                const double sd = (std::hypot(qx, qy) - radius) / body;
                const double alpha = qAlpha(line[x]) / 255.0;
                if (sd > -0.06 && sd < -0.02) { inside += alpha; ++insideCount; }
                else if (sd > 0.02 && sd < 0.06) { outside += alpha; ++outsideCount; }
            }
        }
        in = insideCount ? inside / insideCount : 0;
        out = outsideCount ? outside / outsideCount : 1;
        // Tinted glass tiles are only ~55% opaque: still a full tile.
        if (in > 0.3 && out < 0.12)
            result = size / body;
    }
    if (qEnvironmentVariableIsSet("MANGOOS_DOCK_DEBUG"))
        qWarning("icon %s body %.0fx%.0f inside %.2f outside %.2f -> %.3f", qPrintable(key), bodyW, bodyH, in, out, result);
    m_squircleCache.insert(key, result);
    return result;
}

// "applications:foo.desktop", "preferred://filemanager" or a .desktop file URL.
static KService::Ptr serviceFor(const QString &launcherUrl)
{
    const QUrl url(launcherUrl);
    if (url.scheme() == QLatin1String("applications"))
        return KService::serviceByStorageId(url.path());
    if (url.scheme() == QLatin1String("preferred")) {
        if (url.host() == QLatin1String("filemanager"))
            return KApplicationTrader::preferredService(QStringLiteral("inode/directory"));
        if (url.host() == QLatin1String("browser"))
            return KApplicationTrader::preferredService(QStringLiteral("x-scheme-handler/https"));
        return {};
    }
    if (url.isLocalFile() && url.toLocalFile().endsWith(QLatin1String(".desktop")))
        return KService::Ptr(new KService(url.toLocalFile()));
    return {};
}

QVariantList DockHost::appActions(const QString &launcherUrl) const
{
    QVariantList list;
    const KService::Ptr service = serviceFor(launcherUrl);
    if (!service)
        return list;
    const auto actions = service->actions();
    for (int i = 0; i < actions.size(); ++i) {
        if (actions.at(i).noDisplay() || actions.at(i).isSeparator())
            continue;
        list << QVariantMap{{QStringLiteral("text"), actions.at(i).text()},
                            {QStringLiteral("icon"), actions.at(i).icon()},
                            {QStringLiteral("index"), i}};
    }
    return list;
}

void DockHost::runAppAction(const QString &launcherUrl, int action) const
{
    const KService::Ptr service = serviceFor(launcherUrl);
    if (!service || action < 0 || action >= service->actions().size())
        return;
    auto *job = new KIO::ApplicationLauncherJob(service->actions().at(action));
    job->start();
}

static QString autostartPath(const KService::Ptr &service)
{
    return QStandardPaths::writableLocation(QStandardPaths::ConfigLocation) + QStringLiteral("/autostart/")
        + QFileInfo(service->entryPath()).fileName();
}

bool DockHost::opensAtLogin(const QString &launcherUrl) const
{
    const KService::Ptr service = serviceFor(launcherUrl);
    return service && QFile::exists(autostartPath(service));
}

void DockHost::setOpensAtLogin(const QString &launcherUrl, bool enabled) const
{
    const KService::Ptr service = serviceFor(launcherUrl);
    if (!service)
        return;
    const QString target = autostartPath(service);
    if (enabled) {
        QDir().mkpath(QFileInfo(target).absolutePath());
        QFile::copy(service->entryPath(), target);
    } else {
        QFile::remove(target);
    }
}

void DockHost::invokeKWinShortcut(const QString &name) const
{
    QDBusMessage call = QDBusMessage::createMethodCall(QStringLiteral("org.kde.kglobalaccel"),
        QStringLiteral("/component/kwin"), QStringLiteral("org.kde.kglobalaccel.Component"),
        QStringLiteral("invokeShortcut"));
    call << name;
    QDBusConnection::sessionBus().asyncCall(call);
}

void DockHost::playSound(const QString &name) const
{
    // Theme sounds, so a sound theme can replace the Dock's own.
    static const QHash<QString, QString> fallback{
        {QStringLiteral("mangoos-dock-poof"), QStringLiteral("dock-poof.wav")},
        {QStringLiteral("mangoos-dock-drag-to-trash"), QStringLiteral("move-to-trash.wav")},   // installed by Pantry
    };
    themeSound::play(name, fallback.value(name));
}

// Firefox's .jsonlz4: "mozLz40\0", the decompressed size (LE32), then one
// LZ4 block. A plain LZ4 block decoder keeps the Dock free of extra libraries.
static QByteArray mozLz4Decode(const QByteArray &file)
{
    if (file.size() < 12 || !file.startsWith(QByteArrayLiteral("mozLz40\0")))
        return {};
    const auto *in = reinterpret_cast<const uchar *>(file.constData());
    const quint32 size = in[8] | (in[9] << 8) | (in[10] << 16) | (quint32(in[11]) << 24);
    if (size > 256u * 1024 * 1024)
        return {};
    QByteArray out(size, Qt::Uninitialized);
    auto *dst = reinterpret_cast<uchar *>(out.data());
    qsizetype ip = 12, op = 0;
    const qsizetype end = file.size();
    while (ip < end) {
        const uchar token = in[ip++];
        qsizetype literal = token >> 4;
        if (literal == 15) {
            uchar b;
            do { if (ip >= end) return {}; b = in[ip++]; literal += b; } while (b == 255);
        }
        if (ip + literal > end || op + literal > qsizetype(size)) return {};
        memcpy(dst + op, in + ip, literal);
        ip += literal; op += literal;
        if (ip >= end) break; // the last sequence has no match
        if (ip + 2 > end) return {};
        const qsizetype offset = in[ip] | (in[ip + 1] << 8);
        ip += 2;
        if (offset == 0 || offset > op) return {};
        qsizetype match = (token & 15) + 4;
        if ((token & 15) == 15) {
            uchar b;
            do { if (ip >= end) return {}; b = in[ip++]; match += b; } while (b == 255);
        }
        if (op + match > qsizetype(size)) return {};
        for (qsizetype i = 0; i < match; ++i, ++op) dst[op] = dst[op - offset];
    }
    out.truncate(op);
    return out;
}

QVariantList DockHost::firefoxWindows() const
{
    // The newest session file across the native and Flatpak profiles.
    const QString home = QDir::homePath();
    QString newest;
    QDateTime newestTime;
    for (const QString &root : {home + QStringLiteral("/.mozilla/firefox"),
                                home + QStringLiteral("/.config/mozilla/firefox"),
                                home + QStringLiteral("/.var/app/org.mozilla.firefox/.mozilla/firefox"),
                                home + QStringLiteral("/.var/app/org.mozilla.firefox/config/mozilla/firefox")}) {
        const auto profiles = QDir(root).entryList(QDir::Dirs | QDir::NoDotAndDotDot);
        for (const QString &profile : profiles) {
            const QFileInfo info(root + QLatin1Char('/') + profile + QStringLiteral("/sessionstore-backups/recovery.jsonlz4"));
            if (info.exists() && (newest.isEmpty() || info.lastModified() > newestTime)) {
                newest = info.filePath();
                newestTime = info.lastModified();
            }
        }
    }
    QFile file(newest);
    if (newest.isEmpty() || !file.open(QIODevice::ReadOnly))
        return {};
    const QJsonObject session = QJsonDocument::fromJson(mozLz4Decode(file.readAll())).object();
    QVariantList result;
    for (const QJsonValue &w : session.value(QStringLiteral("windows")).toArray()) {
        const QJsonObject window = w.toObject();
        const QJsonArray tabs = window.value(QStringLiteral("tabs")).toArray();
        const int selected = window.value(QStringLiteral("selected")).toInt(1) - 1;
        QString title;
        if (selected >= 0 && selected < tabs.size()) {
            const QJsonObject tab = tabs.at(selected).toObject();
            const QJsonArray entries = tab.value(QStringLiteral("entries")).toArray();
            const int index = tab.value(QStringLiteral("index")).toInt(entries.size()) - 1;
            if (index >= 0 && index < entries.size())
                title = entries.at(index).toObject().value(QStringLiteral("title")).toString();
        }
        result << QVariantMap{{QStringLiteral("title"), title}, {QStringLiteral("tabs"), tabs.size()}};
    }
    return result;
}

QVariantList DockHost::folderEntries(const QString &url, const QString &sort, int limit) const
{
    QDir dir(QUrl(url).toLocalFile());
    QFileInfoList files = dir.entryInfoList(QDir::AllEntries | QDir::NoDotAndDotDot);
    static const QMimeDatabase mimes;
    const auto added = [](const QFileInfo &f) {
        const QDateTime born = f.birthTime();
        return born.isValid() ? born : f.lastModified();
    };
    std::sort(files.begin(), files.end(), [&](const QFileInfo &a, const QFileInfo &b) {
        if (sort == QLatin1String("modified")) return a.lastModified() > b.lastModified();
        if (sort == QLatin1String("added") || sort == QLatin1String("created")) return added(a) > added(b);
        if (sort == QLatin1String("kind")) {
            const QString ka = mimes.mimeTypeForFile(a).comment(), kb = mimes.mimeTypeForFile(b).comment();
            if (ka != kb) return ka.localeAwareCompare(kb) < 0;
        }
        return a.fileName().localeAwareCompare(b.fileName()) < 0;
    });
    QVariantList list;
    for (const QFileInfo &file : std::as_const(files)) {
        if (list.size() >= limit)
            break;
        const QMimeType mime = mimes.mimeTypeForFile(file);
        const bool image = mime.name().startsWith(QLatin1String("image/")) && file.size() < 40 * 1024 * 1024
            && !mime.name().contains(QLatin1String("svg"));
        list << QVariantMap{{QStringLiteral("name"), file.fileName()},
                            {QStringLiteral("url"), QUrl::fromLocalFile(file.absoluteFilePath()).toString()},
                            {QStringLiteral("icon"), file.isDir() ? QStringLiteral("folder") : mime.iconName()},
                            {QStringLiteral("image"), image},
                            {QStringLiteral("kind"), mime.comment()}};
    }
    return list;
}

void DockHost::showInFileManager(const QString &url) const
{
    // MangoOS's Pantry: open the folder (a file's folder) in a new window.
    const QString pantry = QStandardPaths::findExecutable(QStringLiteral("mangoos-pantry"));
    if (!pantry.isEmpty()) {
        QUrl target(url);
        if (target.isLocalFile() && !QFileInfo(target.toLocalFile()).isDir())
            target = target.adjusted(QUrl::RemoveFilename);
        QProcess::startDetached(pantry, {target.toString()});
        return;
    }
    // The freedesktop FileManager1 interface: Pantry (Nautilus) opens the
    // folder with the file selected.
    QDBusMessage call = QDBusMessage::createMethodCall(QStringLiteral("org.freedesktop.FileManager1"),
        QStringLiteral("/org/freedesktop/FileManager1"), QStringLiteral("org.freedesktop.FileManager1"),
        QStringLiteral("ShowItems"));
    call << QStringList{url} << QString();
    QDBusConnection::sessionBus().asyncCall(call);
}

void DockHost::copyUrls(const QStringList &urls) const
{
    auto *data = new QMimeData;
    QList<QUrl> list;
    for (const QString &url : urls)
        list << QUrl(url);
    data->setUrls(list);
    QGuiApplication::clipboard()->setMimeData(data);
}

int DockHost::genieDuration() const
{
    const QString config = QStandardPaths::writableLocation(QStandardPaths::GenericConfigLocation);
    QSettings kwin(config + QStringLiteral("/kwinrc"), QSettings::IniFormat);
    int ms = kwin.value(QStringLiteral("Effect-mangoos_genie/AnimationDuration"), 500).toInt();
    if (ms <= 0)
        ms = 500;
    QSettings globals(config + QStringLiteral("/kdeglobals"), QSettings::IniFormat);
    const double factor = globals.value(QStringLiteral("KDE/AnimationDurationFactor"), 1.0).toDouble();
    return qRound(ms * (factor > 0 ? factor : 1.0));
}
