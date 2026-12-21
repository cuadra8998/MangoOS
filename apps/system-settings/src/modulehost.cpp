// SPDX-License-Identifier: GPL-3.0-or-later
#include "modulehost.h"

#include <KPluginMetaData>
#include <KQuickConfigModule>
#include <KQuickConfigModuleLoader>

#include <KConfigGroup>
#include <KSharedConfig>

#include <QDBusConnection>
#include <QDBusMessage>
#include <QDBusPendingCallWatcher>
#include <QDBusPendingReply>
#include <QDBusObjectPath>
#include <QDBusArgument>
#include <QRandomGenerator>
#include <crypt.h>
#include <grp.h>
#include <pwd.h>
#include <unistd.h>
#include <QDir>
#include <QFileInfo>
#include <QJsonDocument>
#include <QJsonArray>
#include <QJsonObject>
#include <QDateTime>
#include <QSet>
#include <QHash>
#include <QMap>
#include <algorithm>
#include <QRegularExpression>
#include <QUrl>
#include <QProcess>
#include <QQmlEngine>
#include <QStandardPaths>
#include <QTimer>

namespace
{
const QString QuickDir = QStringLiteral("plasma/kcms/systemsettings");
const QString WidgetDir = QStringLiteral("plasma/kcms/systemsettings_qwidgets");

QString runProcess(const QString &program, const QStringList &args, int timeoutMs)
{
    QProcess process;
    QStringList path = qEnvironmentVariable("PATH").split(QLatin1Char(':'));
    path.prepend(QDir::homePath() + QStringLiteral("/.local/bin"));
    const QString exe = QStandardPaths::findExecutable(program, path);
    if (exe.isEmpty())
        return {};
    process.start(exe, args);
    if (!process.waitForFinished(timeoutMs)) {
        process.kill();
        return {};
    }
    return QString::fromUtf8(process.readAllStandardOutput()).trimmed();
}
} // namespace

ModuleHost::ModuleHost(std::shared_ptr<QQmlEngine> engine, QObject *parent)
    : QObject(parent)
    , m_engine(std::move(engine))
{
}

QObject *ModuleHost::load(const QString &pluginId)
{
    if (auto existing = m_modules.value(pluginId)) {
        existing->load();
        return existing;
    }
    const KPluginMetaData metaData = KPluginMetaData::findPluginById(QuickDir, pluginId);
    if (!metaData.isValid()) {
        m_lastError = QStringLiteral("Settings page %1 is not installed.").arg(pluginId);
        return nullptr;
    }
    const auto result = KQuickConfigModuleLoader::loadModule(metaData, this, {}, m_engine);
    if (!result.plugin) {
        m_lastError = result.errorString;
        return nullptr;
    }
    KQuickConfigModule *module = result.plugin;
    // The page's UI first, then its settings: some pages (Language & Region)
    // reach for their QML engine while loading, as KDE's own app allows.
    if (!module->mainUi()) {
        m_lastError = module->errorString();
        return nullptr;
    }
    module->load();
    // As on macOS, a change takes effect at once: there is no Apply button,
    // so save shortly after the page reports one (a slider drag or several
    // quick clicks land as one save).
    auto *applyTimer = new QTimer(module);
    applyTimer->setSingleShot(true);
    applyTimer->setInterval(250);
    connect(applyTimer, &QTimer::timeout, module, [module] {
        if (module->needsSave())
            module->save();
    });
    connect(module, &KAbstractConfigModule::needsSaveChanged, applyTimer, [module, applyTimer] {
        if (module->needsSave())
            applyTimer->start();
    });
    m_modules.insert(pluginId, module);
    m_lastError.clear();
    return module;
}

QString ModuleHost::moduleName(const QString &pluginId) const
{
    for (const QString &dir : {QuickDir, WidgetDir}) {
        const KPluginMetaData metaData = KPluginMetaData::findPluginById(dir, pluginId);
        if (metaData.isValid())
            return metaData.name();
    }
    return {};
}

bool ModuleHost::isWidgetModule(const QString &pluginId) const
{
    return KPluginMetaData::findPluginById(WidgetDir, pluginId).isValid();
}

void ModuleHost::openExternal(const QString &pluginId) const
{
    QProcess::startDetached(QStringLiteral("kcmshell6"), {pluginId});
}

QVariantMap ModuleHost::runJson(const QString &program, const QStringList &args) const
{
    const QString out = runProcess(program, args, 20000);
    return QJsonDocument::fromJson(out.toUtf8()).object().toVariantMap();
}

QString ModuleHost::runText(const QString &program, const QStringList &args) const
{
    return runProcess(program, args, 20000);
}

void ModuleHost::launch(const QString &program, const QStringList &args) const
{
    QProcess::startDetached(program, args);
}

QString ModuleHost::plasmaScript(const QString &script) const
{
    QDBusMessage call = QDBusMessage::createMethodCall(QStringLiteral("org.kde.plasmashell"),
                                                       QStringLiteral("/PlasmaShell"),
                                                       QStringLiteral("org.kde.PlasmaShell"),
                                                       QStringLiteral("evaluateScript"));
    call << script;
    const QDBusMessage reply = QDBusConnection::sessionBus().call(call, QDBus::Block, 15000);
    if (reply.type() != QDBusMessage::ReplyMessage || reply.arguments().isEmpty())
        return {};
    return reply.arguments().constFirst().toString().trimmed();
}

namespace
{
KConfigGroup configGroup(const QString &file, const QString &group)
{
    KSharedConfig::Ptr config = KSharedConfig::openConfig(file, KConfig::NoGlobals);
    config->reparseConfiguration();
    const QStringList path = group.split(QLatin1Char('/'), Qt::SkipEmptyParts);
    KConfigGroup g = config->group(path.value(0));
    for (int i = 1; i < path.size(); ++i)
        g = g.group(path.at(i));
    return g;
}

QDBusMessage kwinEffects(const QString &method, const QVariantList &args = {})
{
    QDBusMessage call = QDBusMessage::createMethodCall(QStringLiteral("org.kde.KWin"),
                                                       QStringLiteral("/Effects"),
                                                       QStringLiteral("org.kde.kwin.Effects"), method);
    call.setArguments(args);
    return QDBusConnection::sessionBus().call(call, QDBus::Block, 5000);
}
} // namespace

QString ModuleHost::readConfig(const QString &file, const QString &group, const QString &key,
                               const QString &fallback) const
{
    return configGroup(file, group).readEntry(key, fallback);
}

void ModuleHost::writeConfig(const QString &file, const QString &group, const QString &key,
                             const QString &value) const
{
    KConfigGroup g = configGroup(file, group);
    g.writeEntry(key, value, KConfig::Notify);
    g.sync();
}

void ModuleHost::deleteConfig(const QString &file, const QString &group, const QString &key) const
{
    KConfigGroup g = configGroup(file, group);
    g.deleteEntry(key, KConfig::Notify);
    g.sync();
}

void ModuleHost::kwinReconfigure() const
{
    QDBusConnection::sessionBus().call(QDBusMessage::createMethodCall(
        QStringLiteral("org.kde.KWin"), QStringLiteral("/KWin"), QStringLiteral("org.kde.KWin"),
        QStringLiteral("reconfigure")), QDBus::NoBlock);
}

bool ModuleHost::kwinEffectLoaded(const QString &effect) const
{
    const QDBusMessage reply = kwinEffects(QStringLiteral("isEffectLoaded"), {effect});
    return reply.type() == QDBusMessage::ReplyMessage && !reply.arguments().isEmpty()
        && reply.arguments().constFirst().toBool();
}

void ModuleHost::kwinLoadEffect(const QString &effect) const
{
    kwinEffects(QStringLiteral("loadEffect"), {effect});
}

void ModuleHost::kwinUnloadEffect(const QString &effect) const
{
    kwinEffects(QStringLiteral("unloadEffect"), {effect});
}

bool ModuleHost::fileExists(const QString &path) const
{
    return QFileInfo::exists(path);
}

int ModuleHost::runLines(const QString &program, const QStringList &args, const QJSValue &onLine, const QJSValue &onDone)
{
    QStringList path = qEnvironmentVariable("PATH").split(QLatin1Char(':'));
    path.prepend(QDir::homePath() + QStringLiteral("/.local/bin"));
    const QString exe = QStandardPaths::findExecutable(program, path);
    auto *process = new QProcess(this);
    const int id = m_nextRun++;
    m_runs.insert(id, process);
    auto line = std::make_shared<QJSValue>(onLine);
    auto done = std::make_shared<QJSValue>(onDone);
    connect(process, &QProcess::readyReadStandardOutput, this, [process, line] {
        while (process->canReadLine()) {
            const QString text = QString::fromUtf8(process->readLine()).trimmed();
            if (line->isCallable()) line->call({text});
        }
    });
    connect(process, &QProcess::finished, this, [this, id, process, done](int code, QProcess::ExitStatus status) {
        m_runs.remove(id);
        if (done->isCallable()) done->call({status == QProcess::NormalExit ? code : -1});
        process->deleteLater();
    });
    connect(process, &QProcess::errorOccurred, this, [this, id, process, done](QProcess::ProcessError error) {
        if (error != QProcess::FailedToStart) return;
        m_runs.remove(id);
        if (done->isCallable()) done->call({-1});
        process->deleteLater();
    });
    process->start(exe.isEmpty() ? program : exe, args);
    return id;
}

void ModuleHost::stopRun(int id)
{
    if (auto process = m_runs.value(id)) process->kill();
}

void ModuleHost::runAsync(const QString &program, const QStringList &args, const QJSValue &callback, int timeoutMs)
{
    QStringList path = qEnvironmentVariable("PATH").split(QLatin1Char(':'));
    path.prepend(QDir::homePath() + QStringLiteral("/.local/bin"));
    const QString exe = QStandardPaths::findExecutable(program, path);
    auto *process = new QProcess(this);
    // Keep the callback alive with the process.
    auto done = std::make_shared<QJSValue>(callback);
    connect(process, &QProcess::finished, this, [process, done](int code, QProcess::ExitStatus status) {
        if (done->isCallable())
            done->call({status == QProcess::NormalExit ? code : -1,
                        QString::fromUtf8(process->readAllStandardOutput()).trimmed(),
                        QString::fromUtf8(process->readAllStandardError()).trimmed()});
        process->deleteLater();
    });
    connect(process, &QProcess::errorOccurred, this, [process, done](QProcess::ProcessError error) {
        if (error != QProcess::FailedToStart)
            return;
        if (done->isCallable())
            done->call({-1, QString(), process->errorString()});
        process->deleteLater();
    });
    if (timeoutMs > 0)
        QTimer::singleShot(timeoutMs, process, [process] { process->kill(); });
    process->start(exe.isEmpty() ? program : exe, args);
}

namespace
{
const QStringList ImageFilters = {QStringLiteral("*.jpg"), QStringLiteral("*.jpeg"), QStringLiteral("*.png"), QStringLiteral("*.webp")};

// The smallest picture of a wallpaper package, for its thumbnail.
QString packageThumb(const QDir &package)
{
    for (const QString &shot : {QStringLiteral("contents/screenshot.png"), QStringLiteral("contents/screenshot.jpg")})
        if (package.exists(shot))
            return package.filePath(shot);
    QDir images(package.filePath(QStringLiteral("contents/images")));
    QString best;
    long long bestArea = -1;
    static const QRegularExpression size(QStringLiteral("^(\\d+)x(\\d+)"));
    for (const QFileInfo &file : images.entryInfoList(ImageFilters, QDir::Files)) {
        const auto m = size.match(file.fileName());
        const long long area = m.hasMatch() ? m.captured(1).toLongLong() * m.captured(2).toLongLong() : file.size();
        if (bestArea < 0 || area < bestArea) {
            bestArea = area;
            best = file.filePath();
        }
    }
    return best;
}

// The largest picture in a package folder (images or images_dark), the
// one to use when the wallpaper is pinned to its light or dark version.
QString packageFull(const QDir &package, const QString &folder)
{
    QDir images(package.filePath(QStringLiteral("contents/") + folder));
    QString best;
    long long bestArea = -1;
    static const QRegularExpression size(QStringLiteral("^(\\d+)x(\\d+)"));
    for (const QFileInfo &file : images.entryInfoList(ImageFilters, QDir::Files)) {
        const auto m = size.match(file.fileName());
        const long long area = m.hasMatch() ? m.captured(1).toLongLong() * m.captured(2).toLongLong() : file.size();
        if (area > bestArea) {
            bestArea = area;
            best = file.filePath();
        }
    }
    return best;
}

QString packageName(const QDir &package)
{
    QFile file(package.filePath(QStringLiteral("metadata.json")));
    if (file.open(QIODevice::ReadOnly)) {
        const QJsonObject plugin = QJsonDocument::fromJson(file.readAll()).object().value(QStringLiteral("KPlugin")).toObject();
        const QString name = plugin.value(QStringLiteral("Name")).toString();
        if (!name.isEmpty())
            return name;
    }
    return package.dirName();
}
// Times of day, in order: one wallpaper's versions in a set.
const QStringList DayParts = {QStringLiteral("Dawn"), QStringLiteral("Morning"), QStringLiteral("Day"),
                              QStringLiteral("Evening"), QStringLiteral("Dusk"), QStringLiteral("Night")};

// Some themes ship one wallpaper as a package per time of day
// ("Tahoe Beach — Dawn", "— Day", "— Night"...). macOS shows such a
// wallpaper once, with Automatic, Light and Dark versions. Merge each set
// into one package: images = the day picture, images_dark = the night
// one, so Plasma and the lock screen follow the appearance. The other
// times stay available as still versions. Returns part folder -> set folder.
QHash<QString, QString> mergeWallpaperSets(const QDir &dir)
{
    QHash<QString, QString> partOf;
    QMap<QString, QMap<int, QString>> sets; // base folder -> part index -> part folder
    for (const QFileInfo &entry : dir.entryInfoList(QDir::Dirs | QDir::NoDotAndDotDot)) {
        const QString name = entry.fileName();
        const int dash = name.lastIndexOf(QLatin1Char('-'));
        const int part = dash > 0 ? DayParts.indexOf(name.mid(dash + 1)) : -1;
        if (part >= 0 && QDir(entry.filePath()).exists(QStringLiteral("metadata.json")))
            sets[name.left(dash)][part] = name;
    }
    for (auto it = sets.cbegin(); it != sets.cend(); ++it) {
        const QMap<int, QString> &parts = it.value();
        if (parts.size() < 2 || !parts.contains(DayParts.indexOf(QStringLiteral("Night"))))
            continue;
        QString light;
        for (const char *pick : {"Day", "Morning", "Dawn", "Evening", "Dusk"})
            if (parts.contains(DayParts.indexOf(QLatin1String(pick)))) {
                light = parts.value(DayParts.indexOf(QLatin1String(pick)));
                break;
            }
        const QString dark = parts.value(DayParts.indexOf(QStringLiteral("Night")));
        const QString setName = QStringLiteral("MangoOS-Set-") + it.key();
        const QDir setDir(dir.filePath(setName));
        // The set's name: the parts' name without " — Day".
        QString title = packageName(QDir(dir.filePath(light)));
        const int sep = title.lastIndexOf(QStringLiteral(" — "));
        if (sep > 0)
            title.truncate(sep);
        if (!setDir.exists(QStringLiteral("metadata.json"))) {
            dir.mkpath(setName + QStringLiteral("/contents/images"));
            dir.mkpath(setName + QStringLiteral("/contents/images_dark"));
            for (const auto &[from, to] : {std::pair{light, QStringLiteral("images")}, std::pair{dark, QStringLiteral("images_dark")}}) {
                const QString picture = packageFull(QDir(dir.filePath(from)), QStringLiteral("images"));
                if (!picture.isEmpty())
                    QFile::link(picture, setDir.filePath(QStringLiteral("contents/") + to + QLatin1Char('/') + QFileInfo(picture).fileName()));
            }
            QFile meta(setDir.filePath(QStringLiteral("metadata.json")));
            if (meta.open(QIODevice::WriteOnly)) {
                const QJsonObject plugin{{QStringLiteral("Id"), setName}, {QStringLiteral("Name"), title},
                                         {QStringLiteral("Description"), QStringLiteral("Changes with Light and Dark appearance")}};
                meta.write(QJsonDocument(QJsonObject{{QStringLiteral("KPlugin"), plugin}}).toJson());
            }
        }
        for (const QString &part : parts)
            partOf.insert(part, setName);
    }
    return partOf;
}
} // namespace

QVariantList ModuleHost::wallpapers() const
{
    QVariantList out;
    QSet<QString> seen;
    const QString home = QDir::homePath();
    const QList<QPair<QString, QString>> sources = {
        {home + QStringLiteral("/.local/share/wallpapers"), QStringLiteral("MangoOS")},
        {QStringLiteral("/usr/share/wallpapers"), QStringLiteral("More")},
        {home + QStringLiteral("/Pictures"), QStringLiteral("Pictures")},
    };
    for (const auto &[path, group] : sources) {
        // Real paths (/var/home/..., not the /home symlink), as Plasma saves
        // them, so the current wallpaper is recognised.
        const QString real = QFileInfo(path).canonicalFilePath();
        if (real.isEmpty())
            continue;
        QDir dir(real);
        // Time-of-day sets become one wallpaper (only in the user's folder,
        // the one we can write to).
        const QHash<QString, QString> partOf = group == QLatin1String("MangoOS") ? mergeWallpaperSets(dir) : QHash<QString, QString>();
        // Packages (folders with metadata), then loose pictures.
        for (const QFileInfo &entry : dir.entryInfoList(QDir::Dirs | QDir::NoDotAndDotDot, QDir::Name | QDir::IgnoreCase)) {
            const QDir package(entry.filePath());
            if (group == QLatin1String("Pictures") || !package.exists(QStringLiteral("metadata.json")))
                continue;
            // MangoOS is not Bazzite: leave out the base's branded pictures.
            if (entry.fileName().contains(QLatin1String("bazzite"), Qt::CaseInsensitive) || seen.contains(entry.fileName()))
                continue;
            // A set's parts show as its still versions, not on their own.
            if (partOf.contains(entry.fileName()))
                continue;
            // A set's versions: every time of day, each a still picture.
            QVariantList variants;
            for (auto part = partOf.cbegin(); part != partOf.cend(); ++part) {
                if (part.value() != entry.fileName())
                    continue;
                const QDir partDir(dir.filePath(part.key()));
                const QString suffix = part.key().section(QLatin1Char('-'), -1);
                // The day and night pictures are already Light and Dark.
                const QString picture = packageFull(partDir, QStringLiteral("images"));
                const QString light = QFileInfo(packageFull(package, QStringLiteral("images"))).symLinkTarget();
                const QString dark = QFileInfo(packageFull(package, QStringLiteral("images_dark"))).symLinkTarget();
                if (QFileInfo(picture).canonicalFilePath() == QFileInfo(light).canonicalFilePath()
                    || QFileInfo(picture).canonicalFilePath() == QFileInfo(dark).canonicalFilePath())
                    continue;
                variants << QVariantMap{{QStringLiteral("part"), suffix},
                                        {QStringLiteral("order"), DayParts.indexOf(suffix)},
                                        {QStringLiteral("url"), QUrl::fromLocalFile(partDir.absolutePath() + QLatin1Char('/')).toString()},
                                        {QStringLiteral("image"), QUrl::fromLocalFile(picture).toString()}};
            }
            std::sort(variants.begin(), variants.end(), [](const QVariant &a, const QVariant &b) {
                return a.toMap().value(QStringLiteral("order")).toInt() < b.toMap().value(QStringLiteral("order")).toInt();
            });
            const QString thumb = packageThumb(package);
            if (thumb.isEmpty())
                continue;
            seen.insert(entry.fileName());
            out << QVariantMap{{QStringLiteral("group"), group},
                               {QStringLiteral("name"), packageName(package)},
                               {QStringLiteral("url"), QUrl::fromLocalFile(entry.filePath() + QLatin1Char('/')).toString()},
                               {QStringLiteral("thumb"), QUrl::fromLocalFile(thumb).toString()},
                               {QStringLiteral("dark"), package.exists(QStringLiteral("contents/images_dark"))},
                               {QStringLiteral("lightImage"), QUrl::fromLocalFile(packageFull(package, QStringLiteral("images"))).toString()},
                               {QStringLiteral("darkImage"), QUrl::fromLocalFile(packageFull(package, QStringLiteral("images_dark"))).toString()},
                               {QStringLiteral("variants"), variants}};
        }
        for (const QFileInfo &file : dir.entryInfoList(ImageFilters, QDir::Files, QDir::Name | QDir::IgnoreCase)) {
            if (file.fileName().contains(QLatin1String("bazzite"), Qt::CaseInsensitive))
                continue;
            const QString url = QUrl::fromLocalFile(file.filePath()).toString();
            out << QVariantMap{{QStringLiteral("group"), group},
                               {QStringLiteral("name"), file.completeBaseName()},
                               {QStringLiteral("url"), url},
                               {QStringLiteral("thumb"), url},
                               {QStringLiteral("dark"), false}};
        }
    }
    return out;
}

QVariantMap ModuleHost::appInfo(const QString &desktopId) const
{
    QString id = desktopId;
    if (id.endsWith(QLatin1String(".desktop")))
        id.chop(8);
    QVariantMap info{{QStringLiteral("id"), id}, {QStringLiteral("name"), id.section(QLatin1Char('.'), -1)}, {QStringLiteral("icon"), id}};
    const QString path = QStandardPaths::locate(QStandardPaths::ApplicationsLocation, id + QStringLiteral(".desktop"));
    QFile file(path);
    if (path.isEmpty() || !file.open(QIODevice::ReadOnly | QIODevice::Text))
        return info;
    bool main = false;
    while (!file.atEnd()) {
        const QString line = QString::fromUtf8(file.readLine()).trimmed();
        if (line.startsWith(QLatin1Char('[')))
            main = line == QLatin1String("[Desktop Entry]");
        else if (main && line.startsWith(QLatin1String("Name=")))
            info[QStringLiteral("name")] = line.mid(5);
        else if (main && line.startsWith(QLatin1String("Icon=")))
            info[QStringLiteral("icon")] = line.mid(5);
    }
    return info;
}

QVariantList ModuleHost::awakeMinutes(int bins, int binSeconds) const
{
    const double now = QDateTime::currentMSecsSinceEpoch() / 1000.0;
    const double start = now - double(bins) * binSeconds;
    // On: each boot, from its first to its last journal entry (the running
    // one until now).
    QList<QPair<double, double>> on;
    const QJsonArray boots = QJsonDocument::fromJson(
        runProcess(QStringLiteral("journalctl"), {QStringLiteral("--list-boots"), QStringLiteral("--no-pager"), QStringLiteral("-o"), QStringLiteral("json")}, 10000).toUtf8()).array();
    for (const QJsonValue &boot : boots) {
        const QJsonObject b = boot.toObject();
        const double first = b.value(QStringLiteral("first_entry")).toDouble() / 1e6;
        double last = b.value(QStringLiteral("last_entry")).toDouble() / 1e6;
        if (b.value(QStringLiteral("index")).toInt() == 0)
            last = now;
        if (last > start)
            on.append({first, last});
    }
    // Asleep: kernel "suspend entry" to the next "suspend exit".
    QList<QPair<double, double>> asleep;
    const QString log = runProcess(QStringLiteral("journalctl"),
        {QStringLiteral("_TRANSPORT=kernel"), QStringLiteral("--since"), QStringLiteral("@%1").arg(qint64(start)),
         QStringLiteral("--no-pager"), QStringLiteral("-o"), QStringLiteral("short-unix"), QStringLiteral("-g"), QStringLiteral("PM: suspend (entry|exit)")}, 10000);
    double entered = -1;
    for (const QString &line : log.split(QLatin1Char('\n'))) {
        bool ok = false;
        const double t = line.section(QLatin1Char(' '), 0, 0).toDouble(&ok);
        if (!ok)
            continue;
        if (line.contains(QLatin1String("suspend entry")))
            entered = t;
        else if (line.contains(QLatin1String("suspend exit")) && entered >= 0) {
            asleep.append({entered, t});
            entered = -1;
        }
    }
    auto overlap = [](double a0, double a1, double b0, double b1) { return std::max(0.0, std::min(a1, b1) - std::max(a0, b0)); };
    QVariantList out;
    for (int i = 0; i < bins; ++i) {
        const double b0 = start + double(i) * binSeconds, b1 = b0 + binSeconds;
        double seconds = 0;
        for (const auto &o : on)
            seconds += overlap(o.first, o.second, b0, b1);
        for (const auto &s : asleep)
            seconds -= overlap(s.first, s.second, b0, b1);
        out << std::max(0.0, seconds / 60.0);
    }
    return out;
}

// ---- Users & Groups -------------------------------------------------------------------------------
namespace
{
const QString AccountsService = QStringLiteral("org.freedesktop.Accounts");

QVariantMap userProperties(const QString &path)
{
    QDBusMessage get = QDBusMessage::createMethodCall(AccountsService, path, QStringLiteral("org.freedesktop.DBus.Properties"), QStringLiteral("GetAll"));
    get << QStringLiteral("org.freedesktop.Accounts.User");
    const QDBusMessage reply = QDBusConnection::systemBus().call(get, QDBus::Block, 3000);
    if (reply.type() != QDBusMessage::ReplyMessage || reply.arguments().isEmpty())
        return {};
    return qdbus_cast<QVariantMap>(reply.arguments().constFirst());
}
} // namespace

QVariantList ModuleHost::users() const
{
    QVariantList out;
    const QDBusMessage list = QDBusConnection::systemBus().call(
        QDBusMessage::createMethodCall(AccountsService, QStringLiteral("/org/freedesktop/Accounts"), AccountsService, QStringLiteral("ListCachedUsers")),
        QDBus::Block, 3000);
    if (list.type() != QDBusMessage::ReplyMessage || list.arguments().isEmpty())
        return out;
    const auto paths = qdbus_cast<QList<QDBusObjectPath>>(list.arguments().constFirst());
    const uid_t me = getuid();
    for (const QDBusObjectPath &path : paths) {
        const QVariantMap p = userProperties(path.path());
        if (p.isEmpty() || p.value(QStringLiteral("SystemAccount")).toBool())
            continue;
        const QString icon = p.value(QStringLiteral("IconFile")).toString();
        const qulonglong uid = p.value(QStringLiteral("Uid")).toULongLong();
        out << QVariantMap{{QStringLiteral("path"), path.path()},
                           {QStringLiteral("uid"), uid},
                           {QStringLiteral("userName"), p.value(QStringLiteral("UserName"))},
                           {QStringLiteral("realName"), p.value(QStringLiteral("RealName"))},
                           {QStringLiteral("admin"), p.value(QStringLiteral("AccountType")).toInt() == 1},
                           {QStringLiteral("icon"), QFileInfo::exists(icon) ? QUrl::fromLocalFile(icon).toString() : QString()},
                           {QStringLiteral("current"), uid == me}};
    }
    std::sort(out.begin(), out.end(), [](const QVariant &a, const QVariant &b) {
        // You first, then by name.
        const QVariantMap x = a.toMap(), y = b.toMap();
        if (x.value(QStringLiteral("current")).toBool() != y.value(QStringLiteral("current")).toBool())
            return x.value(QStringLiteral("current")).toBool();
        return x.value(QStringLiteral("realName")).toString().localeAwareCompare(y.value(QStringLiteral("realName")).toString()) < 0;
    });
    return out;
}

QVariantList ModuleHost::groups() const
{
    QVariantList out;
    QFile file(QStringLiteral("/etc/group"));
    if (!file.open(QIODevice::ReadOnly | QIODevice::Text))
        return out;
    while (!file.atEnd()) {
        const QStringList f = QString::fromUtf8(file.readLine()).trimmed().split(QLatin1Char(':'));
        if (f.size() < 4)
            continue;
        const int gid = f.at(2).toInt();
        if (gid < 1000 || gid >= 60000)
            continue;
        // A person's own group (same name and id as the person) isn't one people made.
        const passwd *pw = getpwnam(f.at(0).toUtf8().constData());
        if (pw && pw->pw_gid == static_cast<gid_t>(gid))
            continue;
        out << QVariantMap{{QStringLiteral("name"), f.at(0)},
                           {QStringLiteral("gid"), gid},
                           {QStringLiteral("members"), f.at(3).split(QLatin1Char(','), Qt::SkipEmptyParts)}};
    }
    return out;
}

QString ModuleHost::hashPassword(const QString &password) const
{
    char salt[CRYPT_GENSALT_OUTPUT_SIZE];
    if (!crypt_gensalt_rn("$6$", 0, nullptr, 0, salt, sizeof salt))
        return {};
    crypt_data data{};
    const char *hash = crypt_r(password.toUtf8().constData(), salt, &data);
    return hash && hash[0] != '*' ? QString::fromLatin1(hash) : QString();
}

void ModuleHost::accounts(const QString &path, const QString &method, const QVariantList &args, const QJSValue &callback)
{
    const bool manager = path.isEmpty();
    QDBusMessage call = QDBusMessage::createMethodCall(AccountsService, manager ? QStringLiteral("/org/freedesktop/Accounts") : path,
                                                       manager ? AccountsService : QStringLiteral("org.freedesktop.Accounts.User"), method);
    QVariantList typed = args;
    // DeleteUser takes the id as a 64-bit number.
    if (method == QLatin1String("DeleteUser") && !typed.isEmpty())
        typed[0] = QVariant::fromValue<qlonglong>(typed.at(0).toLongLong());
    if ((method == QLatin1String("CreateUser") && typed.size() > 2) || method == QLatin1String("SetAccountType"))
        typed[typed.size() - 1] = QVariant::fromValue<int>(typed.last().toInt());
    call.setArguments(typed);
    call.setInteractiveAuthorizationAllowed(true);
    auto *watcher = new QDBusPendingCallWatcher(QDBusConnection::systemBus().asyncCall(call, 120000), this);
    auto done = std::make_shared<QJSValue>(callback);
    connect(watcher, &QDBusPendingCallWatcher::finished, this, [watcher, done] {
        const QDBusMessage reply = watcher->reply();
        QVariant result;
        if (!reply.arguments().isEmpty()) {
            const QVariant first = reply.arguments().constFirst();
            result = first.canConvert<QDBusObjectPath>() ? QVariant(first.value<QDBusObjectPath>().path()) : first;
        }
        if (done->isCallable())
            done->call({reply.type() == QDBusMessage::ReplyMessage, reply.errorMessage(), QJSValue(result.toString())});
        watcher->deleteLater();
    });
}

// ---- Mouse & Trackpad ------------------------------------------------------------------------------
QVariantList ModuleHost::inputDevices() const
{
    QVariantList out;
    const QString kwin = QStringLiteral("org.kde.KWin");
    const QDBusMessage list = QDBusConnection::sessionBus().call(
        QDBusMessage::createMethodCall(kwin, QStringLiteral("/org/kde/KWin/InputDevice"), QStringLiteral("org.kde.KWin.InputDeviceManager"),
                                       QStringLiteral("ListPointers")), QDBus::Block, 3000);
    QStringList names;
    if (list.type() == QDBusMessage::ReplyMessage && !list.arguments().isEmpty())
        names = list.arguments().constFirst().toStringList();
    for (const QString &sys : names) {
        const QString path = QStringLiteral("/org/kde/KWin/InputDevice/") + sys;
        QDBusMessage get = QDBusMessage::createMethodCall(kwin, path, QStringLiteral("org.freedesktop.DBus.Properties"), QStringLiteral("GetAll"));
        get << QStringLiteral("org.kde.KWin.InputDevice");
        const QDBusMessage reply = QDBusConnection::sessionBus().call(get, QDBus::Block, 3000);
        if (reply.type() != QDBusMessage::ReplyMessage || reply.arguments().isEmpty())
            continue;
        QVariantMap props = qdbus_cast<QVariantMap>(reply.arguments().constFirst());
        if (!props.value(QStringLiteral("pointer")).toBool() || props.value(QStringLiteral("isVirtual")).toBool())
            continue;
        // Plain values only for QML (sizes and areas are structs).
        for (auto it = props.begin(); it != props.end();) {
            if (it.value().canConvert<QDBusArgument>())
                it = props.erase(it);
            else
                ++it;
        }
        props.insert(QStringLiteral("path"), path);
        out << props;
    }
    return out;
}

void ModuleHost::setInputDevice(const QString &path, const QString &property, const QVariant &value) const
{
    QDBusMessage set = QDBusMessage::createMethodCall(QStringLiteral("org.kde.KWin"), path, QStringLiteral("org.freedesktop.DBus.Properties"), QStringLiteral("Set"));
    // KWin's settings are booleans or doubles (acceleration, scroll speed).
    const QVariant typed = value.typeId() == QMetaType::Bool ? value : QVariant(value.toDouble());
    set << QStringLiteral("org.kde.KWin.InputDevice") << property << QVariant::fromValue(QDBusVariant(typed));
    QDBusConnection::sessionBus().call(set, QDBus::NoBlock);
}
