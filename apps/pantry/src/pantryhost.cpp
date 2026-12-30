// SPDX-License-Identifier: GPL-3.0-or-later
#include <QPalette>
#include <QJsonObject>
#include <KPropertiesDialog>
#include <KIO/Global>
#include <KUrlMimeData>
#include <QDrag>
#include <QGuiApplication>
#include <QIcon>
#include <QImage>
#include <QMimeData>
#include <QPixmap>
#include "pantryhost.h"
#include <QRegion>
#include <QJsonArray>
#include <QDBusConnection>
#include <QDBusPendingReply>
#include <QDBusPendingCallWatcher>
#include <QDBusMessage>
#include "../../common/themesound.h"
#include <KConfig>
#include <KConfigGroup>
#include <QColor>

#include <KApplicationTrader>
#include <KFileItemActions>
#include <KFileItemListProperties>
#include <QAction>
#include <QMenu>
#include <KIO/ApplicationLauncherJob>
#include <KIO/CommandLauncherJob>
#include <KIO/DirectorySizeJob>
#include <KIO/FileUndoManager>
#include <KIO/StatJob>
#include <kio/jobtracker.h>
#include <KJobTrackerInterface>
#include <sys/xattr.h>
#include <KFormat>
#include <KService>
#include <KIO/CopyJob>
#include <KIO/DeleteOrTrashJob>
#include <KIO/JobUiDelegateFactory>
#include <KIO/MkdirJob>
#include <KIO/OpenUrlJob>
#include <KIO/RestoreJob>
#include <KIO/DeleteJob>
#include <KIO/OpenWithHandlerInterface>
#include <KTerminalLauncherJob>
#include <KUrlMimeData>
#include <kio/paste.h>
#include <QClipboard>
#include <QDir>
#include <QJsonDocument>
#include <QJSValue>
#include <QCoreApplication>
#include <QProcess>
#include <QStandardPaths>
#include <QLocale>
#include <QDateTime>
#include <QFile>
#include <QFileInfo>
#include <QGuiApplication>
#include <QMimeData>
#include <QStorageInfo>

// File jobs show in Pantry's own progress window (see PantryHost::watch).
static PantryHost *s_host = nullptr;
static void track(KJob *job, const QString &verb = QString(), const QList<QUrl> &sources = {}, const QUrl &destination = {})
{
    if (s_host)
        s_host->watch(job, verb, sources, destination);
}

namespace { QString appearanceState(); }

PantryHost::PantryHost(const QUrl &start, QObject *parent)
    : QObject(parent)
    , m_start(start)
    , m_settings(QStandardPaths::writableLocation(QStandardPaths::ConfigLocation) + QStringLiteral("/mangoosrc"), QSettings::IniFormat)
{
    s_host = this;
    if (!QFile::exists(m_settings.fileName())) m_settings.sync();
    m_watcher.addPath(m_settings.fileName());
    const QString stateDir = QFileInfo(appearanceState()).absolutePath();
    QDir().mkpath(stateDir);
    m_appearanceWatcher.addPath(stateDir);
    connect(&m_appearanceWatcher, &QFileSystemWatcher::directoryChanged, this, [this] { Q_EMIT appearanceChanged(); });
    // The accent lives in kdeglobals, which KDE replaces rather than edits:
    // watch the file again after each change.
    const QString globals = QStandardPaths::writableLocation(QStandardPaths::GenericConfigLocation) + QStringLiteral("/kdeglobals");
    m_accentWatcher.addPath(globals);
    connect(&m_accentWatcher, &QFileSystemWatcher::fileChanged, this, [this, globals] {
        if (!m_accentWatcher.files().contains(globals) && QFile::exists(globals))
            m_accentWatcher.addPath(globals);
        Q_EMIT accentChanged();
    });
    connect(&m_watcher, &QFileSystemWatcher::fileChanged, this, [this] {
        if (!m_watcher.files().contains(m_settings.fileName()) && QFile::exists(m_settings.fileName()))
            m_watcher.addPath(m_settings.fileName());
        m_settings.sync();
        Q_EMIT settingsChanged();
    });
}

namespace
{
QString appearanceState()
{
    return QStandardPaths::writableLocation(QStandardPaths::GenericStateLocation) + QStringLiteral("/mac-tahoe-liquid-kde/appearance.json");
}
} // namespace

bool PantryHost::darkAppearance() const
{
    QFile file(appearanceState());
    if (file.open(QIODevice::ReadOnly)) {
        const QJsonObject state = QJsonDocument::fromJson(file.readAll()).object();
        const QString applied = state.value(QStringLiteral("applied")).toString();
        if (!applied.isEmpty())
            return applied != QLatin1String("light");
    }
    // No state file: the palette apps draw with.
    return QGuiApplication::palette().color(QPalette::Window).lightness() < 128;
}

QString PantryHost::accentColor() const
{
    KConfig globals(QStringLiteral("kdeglobals"));
    const QStringList rgb = globals.group(QStringLiteral("General")).readEntry("AccentColor", QString()).split(QLatin1Char(','));
    if (rgb.size() < 3)
        return {};
    const QColor color(rgb[0].trimmed().toInt(), rgb[1].trimmed().toInt(), rgb[2].trimmed().toInt());
    return color.isValid() ? color.name() : QString();
}

QUrl PantryHost::startUrl() const
{
    if (m_start.isValid())
        return m_start;
    // "New Pantry windows show" (Pantry Settings > General).
    const QString start = setting(QStringLiteral("NewWindowTarget"), QStringLiteral("home")).toString();
    if (start == QLatin1String("recents"))
        return QUrl(QStringLiteral("recentdocuments:/"));
    const QString path = start == QLatin1String("desktop") ? QStandardPaths::writableLocation(QStandardPaths::DesktopLocation)
        : start == QLatin1String("documents") ? QStandardPaths::writableLocation(QStandardPaths::DocumentsLocation)
        : start == QLatin1String("downloads") ? QStandardPaths::writableLocation(QStandardPaths::DownloadLocation)
        : QDir::homePath();
    return QUrl::fromLocalFile(path);
}

QVariant PantryHost::setting(const QString &key, const QVariant &fallback) const
{
    const QVariant value = m_settings.value(QStringLiteral("Pantry/") + key, fallback);
    // INI stores booleans as text.
    if (fallback.typeId() == QMetaType::Bool)
        return value.toString() == QLatin1String("true") || value.toBool();
    return value;
}

void PantryHost::setSetting(const QString &key, const QVariant &value)
{
    m_settings.setValue(QStringLiteral("Pantry/") + key, value);
    m_settings.sync();
    Q_EMIT settingsChanged();
}

void PantryHost::newWindow(const QUrl &url) const
{
    // This Pantry is the one running Pantry: it opens the window itself.
    Q_EMIT const_cast<PantryHost *>(this)->windowRequested(url);
}

void PantryHost::putBack(const QList<QUrl> &urls) const
{
    if (urls.isEmpty())
        return;
    auto *job = KIO::restoreFromTrash(urls);
    job->setUiDelegate(KIO::createDefaultJobUiDelegate(KJobUiDelegate::AutoHandlingEnabled, nullptr));
    job->start();
}

void PantryHost::deleteImmediately(const QList<QUrl> &urls) const
{
    // Only from the Trash's "Delete Immediately…" confirmation.
    if (urls.isEmpty())
        return;
    auto *job = KIO::del(urls, KIO::HideProgressInfo);
    job->setUiDelegate(KIO::createDefaultJobUiDelegate(KJobUiDelegate::AutoHandlingEnabled, nullptr));
    playSound(QStringLiteral("trash-empty"));
}

void PantryHost::emptyTrash() const
{
    // Only from Pantry's "Empty Trash" confirmation; it can't be undone.
    QProcess::startDetached(QStringLiteral("ktrash6"), {QStringLiteral("--empty")});
    playSound(QStringLiteral("trash-empty"));
}

int PantryHost::trashLifetime() const
{
    // ktrashrc's group is the Trash's path, which QSettings can't address.
    const auto read = [](const QString &key) {
        QProcess p;
        p.start(QStringLiteral("kreadconfig6"), {QStringLiteral("--file"), QStringLiteral("ktrashrc"),
            QStringLiteral("--group"), QDir::homePath() + QStringLiteral("/.local/share/Trash"), QStringLiteral("--key"), key});
        p.waitForFinished(2000);
        return QString::fromUtf8(p.readAllStandardOutput()).trimmed();
    };
    if (read(QStringLiteral("UseTimeLimit")) != QLatin1String("true"))
        return 0;
    const int days = read(QStringLiteral("Days")).toInt();
    return days > 0 ? days : 7;
}

void PantryHost::setTrashLifetime(int days) const
{
    // KDE's trash cleans itself by age when UseTimeLimit is on (ktrashrc).
    QProcess::execute(QStringLiteral("kwriteconfig6"), {QStringLiteral("--file"), QStringLiteral("ktrashrc"),
        QStringLiteral("--group"), QDir::homePath() + QStringLiteral("/.local/share/Trash"),
        QStringLiteral("--key"), QStringLiteral("UseTimeLimit"), days > 0 ? QStringLiteral("true") : QStringLiteral("false")});
    if (days > 0)
        QProcess::execute(QStringLiteral("kwriteconfig6"), {QStringLiteral("--file"), QStringLiteral("ktrashrc"),
            QStringLiteral("--group"), QDir::homePath() + QStringLiteral("/.local/share/Trash"),
            QStringLiteral("--key"), QStringLiteral("Days"), QString::number(days)});
}

QUrl PantryHost::home() const
{
    return QUrl::fromLocalFile(QDir::homePath());
}

void PantryHost::open(const QUrl &url) const
{
    // As Dolphin opens files: programs too. An AppImage or a Windows .exe
    // goes to what opens it (Gear Lever, Protontricks...), a program runs, and
    // a script asks whether to open or run it. With programs refused, those
    // didn't open at all (2026-12-30).
    auto *job = new KIO::OpenUrlJob(url);
    job->setUiDelegate(KIO::createDefaultJobUiDelegate(KJobUiDelegate::AutoHandlingEnabled, nullptr));
    job->setRunExecutables(true);
    job->setShowOpenOrExecuteDialog(true);
    job->start();
}

void PantryHost::openWith(const QUrl &url) const
{
    auto *job = new KIO::OpenUrlJob(url);
    job->setUiDelegate(KIO::createDefaultJobUiDelegate(KJobUiDelegate::AutoHandlingEnabled, nullptr));
    job->setShowOpenOrExecuteDialog(false);
    job->setSuggestedFileName(QString());
    job->start();
}

void PantryHost::trash(const QList<QUrl> &urls) const
{
    if (urls.isEmpty())
        return;
    // Trash only; it can be restored, and undone (Ctrl+Z).
    playSound(QStringLiteral("mangoos-move-to-trash"), QStringLiteral("move-to-trash.wav"));
    KIO::CopyJob *job = KIO::trash(urls, KIO::HideProgressInfo);
    KIO::FileUndoManager::self()->recordJob(KIO::FileUndoManager::Trash, urls, QUrl(QStringLiteral("trash:/")), job);
    track(job, QStringLiteral("trash"), urls, QUrl(QStringLiteral("trash:/")));
}

QString PantryHost::newFolder(const QUrl &dir, const QString &name) const
{
    QUrl target = dir;
    QString candidate = name;
    for (int n = 2; dir.isLocalFile() && QFileInfo::exists(QDir(dir.toLocalFile()).filePath(candidate)); ++n)
        candidate = name + QLatin1Char(' ') + QString::number(n);
    target.setPath(QDir(dir.path()).filePath(candidate));
    auto *job = KIO::mkdir(target);
    KIO::FileUndoManager::self()->recordJob(KIO::FileUndoManager::Mkdir, {}, target, job);
    return candidate;
}

void PantryHost::rename(const QUrl &url, const QString &name) const
{
    if (name.isEmpty() || name.contains(QLatin1Char('/')))
        return;
    QUrl target = url.adjusted(QUrl::RemoveFilename);
    target.setPath(target.path() + name);
    if (target != url) {
        KIO::CopyJob *job = KIO::moveAs(url, target, KIO::HideProgressInfo);
        KIO::FileUndoManager::self()->recordJob(KIO::FileUndoManager::Rename, {url}, target, job);
    }
}

void PantryHost::copyToClipboard(const QList<QUrl> &urls, bool cut) const
{
    auto *data = new QMimeData;
    KUrlMimeData::setUrls(urls, urls, data);
    KIO::setClipboardDataCut(data, cut);
    QGuiApplication::clipboard()->setMimeData(data);
}

void PantryHost::paste(const QUrl &dir) const
{
    const QMimeData *data = QGuiApplication::clipboard()->mimeData();
    const QList<QUrl> urls = KUrlMimeData::urlsFromMimeData(data);
    if (urls.isEmpty())
        return;
    const bool cut = KIO::isClipboardDataCut(data);
    KIO::CopyJob *job = cut ? KIO::move(urls, dir, KIO::HideProgressInfo) : KIO::copy(urls, dir, KIO::HideProgressInfo);
    KIO::FileUndoManager::self()->recordCopyJob(job);
    track(job, cut ? QStringLiteral("move") : QStringLiteral("copy"), urls, dir);
}

void PantryHost::duplicate(const QList<QUrl> &urls) const
{
    for (const QUrl &url : urls) {
        if (!url.isLocalFile())
            continue;
        const QFileInfo info(url.toLocalFile());
        const QString suffix = info.isDir() ? QString() : (info.completeSuffix().isEmpty() ? QString() : QLatin1Char('.') + info.completeSuffix());
        const QString base = info.isDir() ? info.fileName() : info.baseName();
        QString name = base + tr(" copy") + suffix;
        for (int n = 2; QFileInfo::exists(info.dir().filePath(name)); ++n)
            name = base + tr(" copy %1").arg(n) + suffix;
        KIO::CopyJob *job = KIO::copyAs(url, QUrl::fromLocalFile(info.dir().filePath(name)), KIO::HideProgressInfo);
        KIO::FileUndoManager::self()->recordCopyJob(job);
        track(job, QStringLiteral("copy"), {url}, QUrl::fromLocalFile(info.absolutePath()));
    }
}

void PantryHost::openTerminal(const QUrl &dir) const
{
    auto *job = new KTerminalLauncherJob(QString());
    job->setWorkingDirectory(dir.toLocalFile());
    job->start();
}

QUrl PantryHost::parentUrl(const QUrl &url) const
{
    const QUrl up = url.adjusted(QUrl::StripTrailingSlash | QUrl::RemoveFilename);
    return up == url ? QUrl() : up.adjusted(QUrl::StripTrailingSlash);
}

QVariantList PantryHost::pathParts(const QUrl &url) const
{
    QVariantList parts;
    const QString hd = macintoshHD().toLocalFile();
    const QVariantMap disk{{QStringLiteral("name"), tr("MangoOS HD")}, {QStringLiteral("url"), macintoshHD()}};
    if (url.isLocalFile()) {
        QString path = QDir::cleanPath(url.toLocalFile());
        if (path == hd) return {disk};
        // Paths through Macintosh HD's links read like macOS: Users, System, …
        const QList<std::pair<QString, QString>> roots{{QStringLiteral("/var/home"), QStringLiteral("Users")},
            {QStringLiteral("/home"), QStringLiteral("Users")}, {QStringLiteral("/usr/share"), QStringLiteral("Library")},
            {QStringLiteral("/usr"), QStringLiteral("System")}};
        for (const auto &[root, label] : roots) {
            if (path == root || path.startsWith(root + QLatin1Char('/'))) {
                parts << disk << QVariantMap{{QStringLiteral("name"), label}, {QStringLiteral("url"), QUrl::fromLocalFile(QDir(hd).filePath(label))}};
                QString walked = root == QLatin1String("/var/home") ? QStringLiteral("/home") : root;
                const QStringList rest = path.mid(root.size()).split(QLatin1Char('/'), Qt::SkipEmptyParts);
                for (const QString &segment : rest) {
                    walked += QLatin1Char('/') + segment;
                    parts << QVariantMap{{QStringLiteral("name"), segment}, {QStringLiteral("url"), QUrl::fromLocalFile(walked)}};
                }
                return parts;
            }
        }
    }
    QUrl u = url.adjusted(QUrl::StripTrailingSlash);
    while (u.isValid() && !u.isEmpty()) {
        QString name = u.fileName();
        if (name.isEmpty()) name = u.isLocalFile() ? tr("MangoOS HD") : (u.scheme() == QLatin1String("trash") ? tr("Trash") : u.toDisplayString());
        parts.prepend(QVariantMap{{QStringLiteral("name"), name}, {QStringLiteral("url"), u.isLocalFile() && u.path() == QLatin1String("/") ? macintoshHD() : u}});
        const QUrl up = parentUrl(u);
        if (!up.isValid() || up == u) break;
        u = up;
    }
    return parts;
}

QString PantryHost::itemsAvailable(const QUrl &dir, int count) const
{
    QString text = count == 1 ? tr("1 item") : tr("%1 items").arg(count);
    if (dir.isLocalFile()) {
        const QStorageInfo storage(dir.toLocalFile());
        if (storage.isValid())
            text += tr(", %1 available").arg(KFormat().formatByteSize(storage.bytesAvailable(), 1, KFormat::MetricBinaryDialect));
    }
    return text;
}

void PantryHost::drop(const QList<QUrl> &urls, const QUrl &target, bool copy) const
{
    QList<QUrl> sources;
    for (const QUrl &url : urls) {
        const QUrl dir = url.adjusted(QUrl::RemoveFilename | QUrl::StripTrailingSlash);
        if (dir.matches(target.adjusted(QUrl::StripTrailingSlash), QUrl::None) || url.matches(target, QUrl::StripTrailingSlash))
            continue; // already there, or onto itself
        sources << url;
    }
    if (sources.isEmpty())
        return;
    bool sameDisk = false;
    if (!copy && target.isLocalFile() && sources.first().isLocalFile()) {
        sameDisk = QStorageInfo(sources.first().toLocalFile()).device() == QStorageInfo(target.toLocalFile()).device();
    }
    // Like macOS: a crumple into the Trash right away; elsewhere the copy
    // sound plays once the files are there (track()).
    if (target.scheme() == QLatin1String("trash"))
        playSound(QStringLiteral("mangoos-move-to-trash"), QStringLiteral("move-to-trash.wav"));
    const bool moving = sameDisk || (!copy && target.scheme() == QLatin1String("trash"));
    KIO::CopyJob *job = moving ? KIO::move(sources, target, KIO::HideProgressInfo) : KIO::copy(sources, target, KIO::HideProgressInfo);
    KIO::FileUndoManager::self()->recordCopyJob(job);
    track(job, target.scheme() == QLatin1String("trash") ? QStringLiteral("trash") : moving ? QStringLiteral("move") : QStringLiteral("copy"), sources, target);
}

QString PantryHost::readText(const QUrl &url) const
{
    QFile file(url.toLocalFile());
    if (!url.isLocalFile() || !file.open(QIODevice::ReadOnly))
        return {};
    return QString::fromUtf8(file.read(256 * 1024));
}

QString PantryHost::defaultAppName(const QString &mimeType) const
{
    const KService::Ptr service = KApplicationTrader::preferredService(mimeType);
    return service ? service->name() : QString();
}

void PantryHost::undo() const
{
    KIO::FileUndoManager::self()->undo();
}

bool PantryHost::canUndo() const
{
    return KIO::FileUndoManager::self()->isUndoAvailable();
}

QString PantryHost::undoText() const
{
    return KIO::FileUndoManager::self()->undoText();
}

// ---- Tags: the freedesktop "user.xdg.tags" attribute, like Dolphin -------
QStringList PantryHost::tags(const QUrl &url) const
{
    if (!url.isLocalFile())
        return {};
    const QByteArray path = QFile::encodeName(url.toLocalFile());
    char buffer[4096];
    const ssize_t size = getxattr(path.constData(), "user.xdg.tags", buffer, sizeof(buffer));
    if (size <= 0)
        return {};
    return QString::fromUtf8(buffer, size).split(QLatin1Char(','), Qt::SkipEmptyParts);
}

void PantryHost::toggleTag(const QList<QUrl> &urls, const QString &tag) const
{
    // Like macOS: if every item has the tag, remove it; otherwise add it.
    bool all = true;
    for (const QUrl &url : urls)
        all = all && tags(url).contains(tag);
    for (const QUrl &url : urls) {
        if (!url.isLocalFile())
            continue;
        QStringList list = tags(url);
        list.removeAll(tag);
        if (!all)
            list << tag;
        const QByteArray path = QFile::encodeName(url.toLocalFile());
        const QByteArray value = list.join(QLatin1Char(',')).toUtf8();
        if (list.isEmpty())
            removexattr(path.constData(), "user.xdg.tags");
        else
            setxattr(path.constData(), "user.xdg.tags", value.constData(), value.size(), 0);
    }
    Q_EMIT tagsChanged();
}

// ---- Open With -------------------------------------------------------------
QVariantList PantryHost::openWithApps(const QString &mimeType) const
{
    QVariantList list;
    const auto services = KApplicationTrader::queryByMimeType(mimeType);
    for (const KService::Ptr &service : services) {
        list << QVariantMap{{QStringLiteral("name"), service->name()},
                            {QStringLiteral("icon"), service->icon()},
                            {QStringLiteral("id"), service->storageId()}};
        if (list.size() >= 12)
            break;
    }
    return list;
}

void PantryHost::openWithApp(const QList<QUrl> &urls, const QString &serviceId) const
{
    const KService::Ptr service = KService::serviceByStorageId(serviceId);
    if (!service)
        return;
    auto *job = new KIO::ApplicationLauncherJob(service);
    job->setUrls(urls);
    job->start();
}

void PantryHost::chooseApp(const QList<QUrl> &urls) const
{
    // KDE's "Open With" chooser.
    auto *job = new KIO::ApplicationLauncherJob();
    job->setUrls(urls);
    job->setUiDelegate(KIO::createDefaultJobUiDelegate(KJobUiDelegate::AutoHandlingEnabled, nullptr));
    job->start();
}

// ---- Compress, alias, path -------------------------------------------------
void PantryHost::compress(const QList<QUrl> &urls) const
{
    if (urls.isEmpty() || !urls.first().isLocalFile())
        return;
    const QFileInfo first(urls.first().toLocalFile());
    const QString dir = first.absolutePath();
    QString base = urls.size() == 1 ? first.fileName() : tr("Archive");
    QString target = QDir(dir).filePath(base + QStringLiteral(".zip"));
    for (int n = 2; QFileInfo::exists(target); ++n)
        target = QDir(dir).filePath(base + QStringLiteral(" %1.zip").arg(n));
    QStringList args{QStringLiteral("-r"), QStringLiteral("-q"), target};
    for (const QUrl &url : urls)
        args << QFileInfo(url.toLocalFile()).fileName();
    auto *job = new KIO::CommandLauncherJob(QStringLiteral("zip"), args);
    job->setWorkingDirectory(dir);
    job->start();
}

void PantryHost::makeAlias(const QList<QUrl> &urls) const
{
    for (const QUrl &url : urls) {
        if (!url.isLocalFile())
            continue;
        const QFileInfo info(url.toLocalFile());
        QString name = info.fileName() + tr(" alias");
        for (int n = 2; QFileInfo::exists(info.dir().filePath(name)) || QFileInfo(info.dir().filePath(name)).isSymLink(); ++n)
            name = info.fileName() + tr(" alias %1").arg(n);
        QFile::link(info.absoluteFilePath(), info.dir().filePath(name));
    }
}

void PantryHost::copyPaths(const QList<QUrl> &urls) const
{
    QStringList paths;
    for (const QUrl &url : urls)
        paths << (url.isLocalFile() ? url.toLocalFile() : url.toDisplayString());
    QGuiApplication::clipboard()->setText(paths.join(QLatin1Char('\n')));
}

// ---- Get Info --------------------------------------------------------------
QVariantMap PantryHost::info(const QUrl &url) const
{
    QVariantMap map;
    if (!url.isLocalFile())
        return map;
    const QFileInfo info(url.toLocalFile());
    const auto when = [](const QDateTime &d) {
        return d.isValid() ? QLocale().toString(d, QStringLiteral("dddd, MMMM d, yyyy 'at' h:mm AP")) : QStringLiteral("--");
    };
    map[QStringLiteral("where")] = info.absolutePath();
    map[QStringLiteral("created")] = when(info.birthTime());
    map[QStringLiteral("modified")] = when(info.lastModified());
    map[QStringLiteral("opened")] = when(info.lastRead());
    map[QStringLiteral("bytes")] = info.isDir() ? -1 : info.size();
    map[QStringLiteral("owner")] = info.owner();
    map[QStringLiteral("writable")] = info.isWritable();
    map[QStringLiteral("hidden")] = info.isHidden();
    return map;
}

void PantryHost::measure(const QUrl &url)
{
    // A folder's total size, reported when KIO has walked it.
    auto *job = KIO::directorySize(url);
    connect(job, &KJob::result, this, [this, job, url] {
        Q_EMIT measured(url, qint64(job->totalSize()), qint64(job->totalFiles() + job->totalSubdirs()));
    });
}

void PantryHost::setDesktopFoldersFirst(bool first) const
{
    // Plasma's desktop is a folder view with its own "folders first" switch.
    const QString script = QStringLiteral("for (const d of desktops()) { d.currentConfigGroup = [\"General\"]; "
                                          "d.writeConfig(\"sortDirsFirst\", %1); d.reloadConfig(); }").arg(first ? "true" : "false");
    QProcess::startDetached(QStringLiteral("qdbus-qt6"), {QStringLiteral("org.kde.plasmashell"), QStringLiteral("/PlasmaShell"),
                                                          QStringLiteral("org.kde.PlasmaShell.evaluateScript"), script});
}

QString PantryHost::standardPath(const QString &name) const
{
    if (name == QLatin1String("desktop")) return QStandardPaths::writableLocation(QStandardPaths::DesktopLocation);
    if (name == QLatin1String("documents")) return QStandardPaths::writableLocation(QStandardPaths::DocumentsLocation);
    if (name == QLatin1String("downloads")) return QStandardPaths::writableLocation(QStandardPaths::DownloadLocation);
    return QDir::homePath();
}

static QVariantList describe(QMenu *menu, QList<QPointer<QAction>> &store)
{
    QVariantList list;
    for (QAction *action : menu->actions()) {
        if (action->isSeparator()) {
            list << QVariantMap{{QStringLiteral("separator"), true}};
            continue;
        }
        if (!action->isVisible())
            continue;
        QString text = action->text();
        text.remove(QLatin1Char('&'));
        QVariantMap entry{{QStringLiteral("text"), text}, {QStringLiteral("icon"), action->icon().name()},
                          {QStringLiteral("enabled"), action->isEnabled()}};
        if (action->menu())
            entry[QStringLiteral("submenu")] = describe(action->menu(), store);
        else {
            entry[QStringLiteral("id")] = store.size();
            store << action;
        }
        list << entry;
    }
    return list;
}

QVariantList PantryHost::fileActions(const QList<QUrl> &urls, const QString &source)
{
    // The actions live as long as the next request (the open menu uses them).
    if (source == QLatin1String("plugins")) {
        delete m_fileActionOwner;
        m_fileActionOwner = new QObject(this);
        m_fileActions.clear();
    } else if (!m_fileActionOwner) {
        m_fileActionOwner = new QObject(this);
    }
    KFileItemList items;
    for (const QUrl &url : urls)
        items << KFileItem(url);
    if (items.isEmpty())
        return {};
    auto *actions = new KFileItemActions(m_fileActionOwner);
    actions->setItemListProperties(KFileItemListProperties(items));
    auto *menu = new QMenu();
    menu->setParent(nullptr);
    QObject::connect(m_fileActionOwner, &QObject::destroyed, menu, [menu] { delete menu; });
    actions->addActionsTo(menu, source == QLatin1String("plugins") ? KFileItemActions::MenuActionSource::Plugins
                                                                   : KFileItemActions::MenuActionSource::Services);
    return describe(menu, m_fileActions);
}

void PantryHost::triggerFileAction(int id)
{
    if (id >= 0 && id < m_fileActions.size() && m_fileActions.at(id))
        m_fileActions.at(id)->trigger();
}

void PantryHost::showProperties(const QList<QUrl> &urls) const
{
    if (!urls.isEmpty())
        KPropertiesDialog::showDialog(urls, nullptr, false);
}

void PantryHost::newFolderWith(const QUrl &dir, const QList<QUrl> &urls) const
{
    if (urls.isEmpty() || !dir.isLocalFile())
        return;
    QString name = tr("New Folder With Items");
    for (int n = 2; QFileInfo::exists(QDir(dir.toLocalFile()).filePath(name)); ++n)
        name = tr("New Folder With Items %1").arg(n);
    const QUrl target = QUrl::fromLocalFile(QDir(dir.toLocalFile()).filePath(name));
    auto *mkdir = KIO::mkdir(target);
    connect(mkdir, &KJob::result, this, [target, urls](KJob *job) {
        if (job->error()) return;
        KIO::CopyJob *move = KIO::move(urls, target, KIO::HideProgressInfo);
        KIO::FileUndoManager::self()->recordCopyJob(move);
        track(move, QStringLiteral("move"), urls, target);
    });
}

QUrl PantryHost::tagFolder(const QString &tag) const
{
    const QString base = QStandardPaths::writableLocation(QStandardPaths::GenericCacheLocation) + QStringLiteral("/mangoos/tags/") + tag;
    QDir dir(base);
    dir.removeRecursively();
    QDir().mkpath(base);
    const QString home = QDir::homePath();
    int seen = 0;
    QStringList queue{home};
    while (!queue.isEmpty() && seen < 60000) {
        const QString current = queue.takeFirst();
        const int depth = current.count(QLatin1Char('/')) - home.count(QLatin1Char('/'));
        const QFileInfoList entries = QDir(current).entryInfoList(QDir::AllEntries | QDir::NoDotAndDotDot | QDir::NoSymLinks);
        for (const QFileInfo &entry : entries) {
            ++seen;
            if (tags(QUrl::fromLocalFile(entry.absoluteFilePath())).contains(tag)) {
                QString name = entry.fileName();
                for (int n = 2; QFileInfo::exists(dir.filePath(name)) || QFileInfo(dir.filePath(name)).isSymLink(); ++n)
                    name = entry.completeBaseName() + QStringLiteral(" %1").arg(n) + (entry.suffix().isEmpty() ? QString() : QLatin1Char('.') + entry.suffix());
                QFile::link(entry.absoluteFilePath(), dir.filePath(name));
            }
            if (entry.isDir() && depth < 7 && !entry.fileName().startsWith(QLatin1Char('.')) && entry.fileName() != QLatin1String("node_modules"))
                queue << entry.absoluteFilePath();
        }
    }
    return QUrl::fromLocalFile(base);
}

void PantryHost::playSound(const QString &name, const QString &fallback) const
{
    themeSound::play(name, fallback);
}

void PantryHost::hidePlasmaDesktopIcons() const
{
    // Point Plasma's desktop folder view at an empty folder; Pantry draws
    // the Desktop folder's icons and the disks itself.
    const QString empty = QStandardPaths::writableLocation(QStandardPaths::GenericDataLocation) + QStringLiteral("/mangoos/empty-desktop");
    QDir().mkpath(empty);
    const QString script = QStringLiteral("for (const d of desktops()) { d.currentConfigGroup = [\"General\"]; "
                                          "if (d.readConfig(\"url\", \"\") !== \"file://%1\") { d.writeConfig(\"url\", \"file://%1\"); d.reloadConfig(); } }").arg(empty);
    QProcess::startDetached(QStringLiteral("qdbus-qt6"), {QStringLiteral("org.kde.plasmashell"), QStringLiteral("/PlasmaShell"),
                                                          QStringLiteral("org.kde.PlasmaShell.evaluateScript"), script});
}

void PantryHost::passDesktopWidgets(QWindow *window)
{
    m_desktopWindow = window;
    if (!m_widgetsTimer) {
        m_widgetsTimer = new QTimer(this);
        m_widgetsTimer->setSingleShot(true);
        m_widgetsTimer->setInterval(400);
        connect(m_widgetsTimer, &QTimer::timeout, this, &PantryHost::readDesktopWidgets);
        // Plasma saves where its widgets are in its desktop's config, which
        // KConfig replaces rather than edits: watch the folder.
        m_widgetsWatcher.addPath(QStandardPaths::writableLocation(QStandardPaths::GenericConfigLocation));
        connect(&m_widgetsWatcher, &QFileSystemWatcher::directoryChanged, m_widgetsTimer, qOverload<>(&QTimer::start));
        if (window) {
            connect(window, &QWindow::widthChanged, m_widgetsTimer, qOverload<>(&QTimer::start));
            connect(window, &QWindow::heightChanged, m_widgetsTimer, qOverload<>(&QTimer::start));
            connect(window, &QWindow::visibleChanged, m_widgetsTimer, qOverload<>(&QTimer::start));
        }
    }
    m_widgetsTimer->start();
}

void PantryHost::readDesktopWidgets()
{
    // Plasma's scripting gives each widget's place on the screen; Pantry's
    // desktop starts below the menu bar (the top panels' height).
    const QString script = QStringLiteral(
        "let top = 0; for (const p of panels()) if (p.screen === 0 && p.location === \"top\") top += p.height;"
        " const out = []; for (const d of desktops()) if (d.screen === 0) for (const w of d.widgets()) {"
        " const r = w.geometry; out.push([r.x, r.y - top, r.width, r.height]); } print(JSON.stringify(out));");
    QDBusMessage call = QDBusMessage::createMethodCall(QStringLiteral("org.kde.plasmashell"), QStringLiteral("/PlasmaShell"),
                                                       QStringLiteral("org.kde.PlasmaShell"), QStringLiteral("evaluateScript"));
    call << script;
    auto *watcher = new QDBusPendingCallWatcher(QDBusConnection::sessionBus().asyncCall(call), this);
    connect(watcher, &QDBusPendingCallWatcher::finished, this, [this](QDBusPendingCallWatcher *w) {
        w->deleteLater();
        QDBusPendingReply<QString> reply = *w;
        if (!m_desktopWindow || reply.isError())
            return;
        QRegion region(QRect(QPoint(0, 0), m_desktopWindow->size()));
        const QJsonArray rects = QJsonDocument::fromJson(reply.value().toUtf8()).array();
        for (const QJsonValue &v : rects) {
            const QJsonArray r = v.toArray();
            if (r.size() == 4)
                region -= QRect(r[0].toInt(), r[1].toInt(), r[2].toInt(), r[3].toInt());
        }
        // Tahoe's menu glass owns the window's input mask (it sets it on
        // every frame): its input-only surfaces leave the widgets to Plasma.
        QVariantList surfaces;
        for (const QRect &r : region)
            surfaces.append(QVariantMap{{QStringLiteral("x"), r.x()}, {QStringLiteral("y"), r.y()},
                                        {QStringLiteral("width"), r.width()}, {QStringLiteral("height"), r.height()},
                                        {QStringLiteral("glass"), false}});
        if (surfaces != m_desktopInputSurfaces) {
            m_desktopInputSurfaces = surfaces;
            Q_EMIT desktopInputSurfacesChanged();
        }
    });
}

void PantryHost::editWidgets() const
{
    // macOS's "Edit Widgets…": Plasma's edit mode for the desktop widgets.
    QDBusMessage call = QDBusMessage::createMethodCall(QStringLiteral("org.kde.plasmashell"), QStringLiteral("/PlasmaShell"),
                                                       QStringLiteral("org.freedesktop.DBus.Properties"), QStringLiteral("Set"));
    call << QStringLiteral("org.kde.PlasmaShell") << QStringLiteral("editMode") << QVariant::fromValue(QDBusVariant(true));
    QDBusConnection::sessionBus().asyncCall(call);
}

void PantryHost::changeWallpaper() const
{
    // MangoOS System Settings' Wallpaper page, else KDE's.
    if (!QStandardPaths::findExecutable(QStringLiteral("mangoos-system-settings")).isEmpty())
        QProcess::startDetached(QStringLiteral("mangoos-system-settings"), {QStringLiteral("wallpaper")});
    else
        QProcess::startDetached(QStringLiteral("kcmshell6"), {QStringLiteral("kcm_wallpaper")});
}

// ---- Pantry's progress window ---------------------------------------------
void PantryHost::watch(KJob *job, const QString &verb, const QList<QUrl> &sources, const QUrl &destination)
{
    if (!job)
        return;
    const int id = m_nextOperation++;
    QString name = sources.isEmpty() ? QString() : sources.first().fileName();
    QString target = destination.fileName();
    if (destination.isLocalFile() && destination.toLocalFile() == QDir::homePath()) target = QDir::home().dirName();
    if (destination.scheme() == QLatin1String("trash")) target = tr("Trash");
    m_operations << Operation{id, job, verb, name, target, int(sources.size()), QDateTime::currentMSecsSinceEpoch()};
    const auto changed = [this] { Q_EMIT operationsChanged(); };
    connect(job, &KJob::percentChanged, this, changed);
    connect(job, &KJob::processedAmountChanged, this, changed);
    connect(job, &KJob::totalAmountChanged, this, changed);
    connect(job, &KJob::result, this, [this, id, verb, dest = destination](KJob *finished) {
        qint64 started = 0;
        for (int i = 0; i < m_operations.size(); ++i)
            if (m_operations[i].id == id) { started = m_operations[i].started; m_operations.removeAt(i); break; }
        Q_EMIT operationsChanged();
        // macOS's file copy sound once a copy or move is done (drag, paste
        // or duplicate); moves into the Trash already crumpled.
        Q_UNUSED(started);
        if (!finished->error() && (verb == QLatin1String("copy") || verb == QLatin1String("move"))
            && dest.scheme() != QLatin1String("trash"))
            playSound(QStringLiteral("mangoos-file-copy"), QStringLiteral("drop.wav"));
    });
    Q_EMIT operationsChanged();
}

QVariantList PantryHost::operations() const
{
    QVariantList list;
    const qint64 now = QDateTime::currentMSecsSinceEpoch();
    for (const Operation &op : m_operations) {
        if (!op.job)
            continue;
        const QString what = op.count == 1 ? QStringLiteral("“%1”").arg(op.name) : tr("%1 items").arg(op.count);
        QString title = op.verb == QLatin1String("move") ? tr("Moving %1 to “%2”").arg(what, op.destination)
            : op.verb == QLatin1String("trash") ? tr("Moving %1 to the Trash").arg(what)
            : tr("Copying %1 to “%2”").arg(what, op.destination);
        const qulonglong total = op.job->totalAmount(KJob::Bytes), done = op.job->processedAmount(KJob::Bytes);
        QString detail;
        if (total > 0) {
            detail = tr("%1 of %2").arg(KFormat().formatByteSize(done), KFormat().formatByteSize(total));
            const qint64 elapsed = now - op.started;
            if (done > 0 && elapsed > 1000) {
                const qint64 left = qint64(double(total - done) * elapsed / double(done) / 1000.0);
                detail += left < 60 ? tr(" — About %1 seconds").arg(qMax<qint64>(1, left))
                                    : tr(" — About %1 minutes").arg((left + 59) / 60);
            }
        } else {
            detail = tr("Preparing…");
        }
        list << QVariantMap{{QStringLiteral("id"), op.id}, {QStringLiteral("title"), title}, {QStringLiteral("detail"), detail},
                            {QStringLiteral("percent"), int(op.job->percent())}, {QStringLiteral("age"), now - op.started}};
    }
    return list;
}

void PantryHost::stopOperation(int id) const
{
    for (const Operation &op : m_operations)
        if (op.id == id && op.job)
            op.job->kill(KJob::EmitResult);
}

QUrl PantryHost::macintoshHD() const
{
    // A folder of links standing for the disk's top level, like macOS.
    const QString base = QStandardPaths::writableLocation(QStandardPaths::GenericCacheLocation) + QStringLiteral("/mangoos/Macintosh HD");  // (shown as MangoOS HD; the folder keeps its name so saved places still open)
    QDir().mkpath(base);
    const QString apps = QDir::home().exists(QStringLiteral("Applications")) ? QDir::home().filePath(QStringLiteral("Applications"))
                                                                              : QStringLiteral("/usr/share/applications");
    const QList<std::pair<QString, QString>> links{
        {QStringLiteral("Applications"), apps}, {QStringLiteral("Library"), QStringLiteral("/usr/share")},
        {QStringLiteral("System"), QStringLiteral("/usr")}, {QStringLiteral("Users"), QStringLiteral("/home")}};
    for (const auto &[name, target] : links) {
        const QString link = QDir(base).filePath(name);
        if (QFileInfo(link).symLinkTarget() != target) {
            QFile::remove(link);
            QFile::link(target, link);
        }
    }
    return QUrl::fromLocalFile(base);
}

static QString jsonPath(const QString &name)
{
    return QStandardPaths::writableLocation(QStandardPaths::ConfigLocation) + QStringLiteral("/mangoos/") + name + QStringLiteral(".json");
}

QVariant PantryHost::readJson(const QString &name) const
{
    QFile file(jsonPath(name));
    if (!file.open(QIODevice::ReadOnly))
        return {};
    return QJsonDocument::fromJson(file.readAll()).toVariant();
}

void PantryHost::writeJson(const QString &name, const QVariant &value) const
{
    QDir().mkpath(QFileInfo(jsonPath(name)).absolutePath());
    QFile file(jsonPath(name));
    if (file.open(QIODevice::WriteOnly | QIODevice::Truncate))
    {
        // QML objects arrive wrapped as QJSValue.
        const QVariant plain = value.canConvert<QJSValue>() ? value.value<QJSValue>().toVariant() : value;
        file.write(QJsonDocument::fromVariant(plain).toJson(QJsonDocument::Compact));
    }
}

qint64 PantryHost::fileTime(const QUrl &url, const QString &which) const
{
    const QFileInfo info(url.toLocalFile());
    QDateTime time = which == QLatin1String("opened") ? info.lastRead()
        : which == QLatin1String("modified") ? info.lastModified() : info.birthTime();
    if (!time.isValid()) time = info.lastModified();
    return time.toMSecsSinceEpoch();
}

int PantryHost::startDrag(const QStringList &urls, const QVariant &image)
{
    QList<QUrl> list;
    for (const QString &u : urls)
        list << QUrl(u);
    if (list.isEmpty())
        return Qt::IgnoreAction;
    auto *mime = new QMimeData;
    // text/uri-list (and KDE's own list) for ordinary apps...
    KUrlMimeData::setUrls(list, list, mime);
    // ...and the document portal, so sandboxed apps (Flatpak Firefox,
    // for example) are allowed to read the files they're given.
    KUrlMimeData::exportUrlsToPortal(mime);
    mime->setText(QStringList(urls).join(QLatin1Char('\n')));

    auto *drag = new QDrag(this);
    drag->setMimeData(mime);
    QImage picture = image.value<QImage>();
    if (picture.isNull())
        picture = QIcon::fromTheme(KIO::iconNameForUrl(list.first())).pixmap(64, 64).toImage();
    if (!picture.isNull()) {
        const QPixmap pixmap = QPixmap::fromImage(picture.scaled(64, 64, Qt::KeepAspectRatio, Qt::SmoothTransformation));
        drag->setPixmap(pixmap);
        drag->setHotSpot(QPoint(pixmap.width() / 2, pixmap.height() / 2));
    }
    return drag->exec(Qt::MoveAction | Qt::CopyAction | Qt::LinkAction, Qt::MoveAction);
}
