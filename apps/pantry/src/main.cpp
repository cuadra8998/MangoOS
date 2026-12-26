// SPDX-License-Identifier: GPL-3.0-or-later
// MangoOS Pantry - macOS 26's file manager, built on KDE's file libraries (KIO).
// The first instance owns the desktop and stays running (like macOS);
// later launches ask it for a window over D-Bus and exit.
#include <QApplication>
#include <QCommandLineParser>
#include <QDBusConnection>
#include <QDBusConnectionInterface>
#include <QDBusMessage>
#include <QDateTime>
#include <QDir>
#include <QLoggingCategory>
#include <QQmlApplicationEngine>
#include <QQmlContext>
#include <QQuickStyle>
#include <QQuickWindow>
#include <QSettings>
#include <QStandardPaths>
#include <QSocketNotifier>
#include <QTimer>
#include <QUrl>

#include <csignal>
#include <cstdio>
#include <sys/socket.h>
#include <unistd.h>

#include "pantrybus.h"
#include "pantryhost.h"
#include "windowbuttons.h"
#include "folderlooks.h"
#include <KLocalizedContext>
#include "foldermodel.h"
#include "localdrop.h"
#include "wallpaperink.h"
#include "placesmodel.h"
#include "thumbnails.h"

#include <sys/prctl.h>

#include <QFile>
#include <QSaveFile>

// Pantry was called Finder until December 2026. Move what still has the old
// name over, once: its settings (mangoosrc [Finder]), its windows' size and
// view (mangoos.org/mangoos-finder.conf) and the folder and trash handlers
// (mimeapps.list).
static void moveOldName()
{
    const QString config = QStandardPaths::writableLocation(QStandardPaths::ConfigLocation);
    const QString oldWindows = config + QStringLiteral("/mangoos.org/mangoos-finder.conf");
    const QString windows = config + QStringLiteral("/mangoos.org/mangoos-pantry.conf");
    if (QFile::exists(oldWindows)) {
        if (!QFile::exists(windows)) {
            QSettings from(oldWindows, QSettings::IniFormat);
            QSettings to(windows, QSettings::IniFormat);
            from.beginGroup(QStringLiteral("Finder"));
            to.beginGroup(QStringLiteral("Pantry"));
            for (const QString &key : from.childKeys()) to.setValue(key, from.value(key));
            to.endGroup();
            to.sync();
        }
        QFile::remove(oldWindows);
    }
    QSettings settings(config + QStringLiteral("/mangoosrc"), QSettings::IniFormat);
    settings.beginGroup(QStringLiteral("Finder"));
    const QStringList keys = settings.childKeys();
    QVariantMap values;
    for (const QString &key : keys) values.insert(key, settings.value(key));
    settings.endGroup();
    if (!keys.isEmpty()) {
        for (auto it = values.cbegin(); it != values.cend(); ++it) {
            const QString key = QStringLiteral("Pantry/") + it.key();
            if (!settings.contains(key)) settings.setValue(key, it.value());
        }
        settings.remove(QStringLiteral("Finder"));
        settings.sync();
    }

    QFile mime(config + QStringLiteral("/mimeapps.list"));
    if (!mime.open(QIODevice::ReadOnly)) return;
    QByteArray list = mime.readAll();
    mime.close();
    if (!list.contains("org.mangoos.Finder.desktop")) return;
    list.replace("org.mangoos.Finder.desktop", "org.mangoos.Pantry.desktop");
    QSaveFile save(mime.fileName());
    if (save.open(QIODevice::WriteOnly)) {
        save.write(list);
        save.commit();
    }
}

// SIGTERM/SIGINT/SIGHUP arrive here and are handed to the event loop, so
// Pantry can fade the desktop out before it goes.
static int s_signalPipe[2];
static void onSignal(int)
{
    const char c = 1;
    [[maybe_unused]] auto n = ::write(s_signalPipe[1], &c, 1);
}

int main(int argc, char *argv[])
{
    // Quiet Qt's SVG size notice for very large icon renders.
    QLoggingCategory::setFilterRules(QStringLiteral("qt.svg.draw=false"));
    QQuickWindow::setDefaultAlphaBuffer(true);
    QApplication app(argc, argv);
    // The process is called "Pantry", the name it shows everywhere
    // (Activity Monitor, top, ps).
    prctl(PR_SET_NAME, "Pantry", 0, 0, 0);
    app.setApplicationName(QStringLiteral("mangoos-pantry"));
    app.setApplicationDisplayName(QStringLiteral("Pantry"));
    app.setOrganizationDomain(QStringLiteral("mangoos.org"));
    app.setDesktopFileName(QStringLiteral("org.mangoos.Pantry"));
    QQuickStyle::setStyle(QStringLiteral("org.kde.desktop"));

    moveOldName();

    QCommandLineParser parser;
    parser.addPositionalArgument(QStringLiteral("url"), QStringLiteral("Folder to show"));
    const QCommandLineOption settingsOption(QStringLiteral("settings"), QStringLiteral("Open Pantry Settings"));
    const QCommandLineOption desktopOption(QStringLiteral("desktop"), QStringLiteral("Start with the session: the desktop only"));
    const QCommandLineOption localDropOption(QStringLiteral("localdrop"),
        QStringLiteral("LocalDrop discovery: off, minutes, everyone; or status to print it"), QStringLiteral("mode"));
    parser.addOption(settingsOption);
    parser.addOption(desktopOption);
    parser.addOption(localDropOption);
    parser.process(app);
    QUrl start;
    if (!parser.positionalArguments().isEmpty())
        start = QUrl::fromUserInput(parser.positionalArguments().first(), QDir::currentPath(), QUrl::AssumeLocalFile);

    QDBusConnection bus = QDBusConnection::sessionBus();
    // LocalDrop from Control Center: print or change who can discover this computer.
    if (parser.isSet(localDropOption)) {
        QSettings settings(QStandardPaths::writableLocation(QStandardPaths::ConfigLocation) + QStringLiteral("/mangoosrc"), QSettings::IniFormat);
        const QString mode = parser.value(localDropOption);
        if (mode == QLatin1String("status")) {
            QString now = settings.value(QStringLiteral("LocalDrop/Mode"), QStringLiteral("everyone")).toString();
            const qint64 left = QDateTime::currentDateTimeUtc().secsTo(settings.value(QStringLiteral("LocalDrop/Until")).toDateTime());
            if (now == QLatin1String("minutes"))
                now = left > 0 ? QStringLiteral("minutes %1").arg((left + 59) / 60) : QStringLiteral("off");
            printf("%s\n", qPrintable(now));
            return 0;
        }
        if (bus.interface()->isServiceRegistered(QStringLiteral("org.mangoos.Pantry"))) {
            auto call = QDBusMessage::createMethodCall(QStringLiteral("org.mangoos.Pantry"), QStringLiteral("/Pantry"),
                QStringLiteral("org.mangoos.Pantry"), QStringLiteral("SetLocalDropMode"));
            call << mode;
            bus.call(call, QDBus::Block, 5000);
        } else {
            LocalDrop(&settings).setMode(mode);
        }
        return 0;
    }
    // Already running? Hand the request over.
    if (!bus.registerService(QStringLiteral("org.mangoos.Pantry"))) {
        if (!parser.isSet(desktopOption)) {
            auto call = QDBusMessage::createMethodCall(QStringLiteral("org.mangoos.Pantry"), QStringLiteral("/Pantry"),
                QStringLiteral("org.mangoos.Pantry"), parser.isSet(settingsOption) ? QStringLiteral("ShowSettings") : QStringLiteral("OpenWindow"));
            if (!parser.isSet(settingsOption))
                call << start.toString();
            bus.call(call, QDBus::Block, 5000);
        }
        return 0;
    }
    app.setQuitOnLastWindowClosed(false);
    PantryBus pantryBus;
    bus.registerObject(QStringLiteral("/Pantry"), &pantryBus, QDBusConnection::ExportScriptableSlots);
    // Take FileManager1 when nobody else has it (Nautilus may own it).
    if (bus.registerService(QStringLiteral("org.freedesktop.FileManager1")))
        bus.registerObject(QStringLiteral("/org/freedesktop/FileManager1"), new FileManagerBus(&pantryBus),
                           QDBusConnection::ExportScriptableSlots);

    // Quitting: let QML fade the desktop out, but never hang on it.
    QObject::connect(&pantryBus, &PantryBus::quitRequested, &app, [] {
        QTimer::singleShot(1500, qApp, &QCoreApplication::quit);
    });
    if (::socketpair(AF_UNIX, SOCK_STREAM, 0, s_signalPipe) == 0) {
        auto *notifier = new QSocketNotifier(s_signalPipe[0], QSocketNotifier::Read, &app);
        QObject::connect(notifier, &QSocketNotifier::activated, &app, [&pantryBus] {
            char c;
            [[maybe_unused]] auto n = ::read(s_signalPipe[0], &c, 1);
            Q_EMIT pantryBus.quitRequested();
        });
        struct sigaction action = {};
        action.sa_handler = onSignal;
        sigemptyset(&action.sa_mask);
        action.sa_flags = SA_RESTART;
        for (int sig : {SIGTERM, SIGINT, SIGHUP})
            sigaction(sig, &action, nullptr);
    }

    qmlRegisterType<FolderModel>("org.mangoos.pantry", 1, 0, "FolderModel");
    QQmlApplicationEngine engine;
    PantryHost host(QUrl{});
    PlacesModel places;
    // LocalDrop (AirDrop on LocalSend): its visibility is applied at login.
    QSettings localDropSettings(QStandardPaths::writableLocation(QStandardPaths::ConfigLocation) + QStringLiteral("/mangoosrc"), QSettings::IniFormat);
    LocalDrop localDrop(&localDropSettings);
    localDrop.start();
    QObject::connect(&pantryBus, &PantryBus::localDropModeRequested, &localDrop, &LocalDrop::setMode);
    // Someone asks to send files: macOS plays AirDrop's invitation sound.
    QObject::connect(&localDrop, &LocalDrop::showRequested, &host,
                     [&host] { host.playSound(QStringLiteral("mangoos-localdrop-invite")); });
    engine.addImageProvider(QStringLiteral("thumb"), new ThumbnailProvider);
    engine.rootContext()->setContextProperty(QStringLiteral("host"), &host);
    WindowButtons windowButtons;
    engine.rootContext()->setContextProperty(QStringLiteral("windowButtons"), &windowButtons);
    engine.rootContext()->setContextProperty(QStringLiteral("places"), &places);
    engine.rootContext()->setContextProperty(QStringLiteral("localDrop"), &localDrop);
    WallpaperInk wallpaper;
    engine.rootContext()->setContextProperty(QStringLiteral("wallpaper"), &wallpaper);
    engine.rootContext()->setContextProperty(QStringLiteral("pantryBus"), &pantryBus);
    FolderLooks folderLooks(&host);
    engine.rootContext()->setContextProperty(QStringLiteral("folderLooks"), &folderLooks);
    ColorsHost colorsHost;
    engine.rootContext()->setContextProperty(QStringLiteral("colorsHost"), &colorsHost);
    // i18n() in QML (the Colors panel is shared with System Settings).
    engine.rootContext()->setContextObject(new KLocalizedContext(&engine));
    engine.load(QUrl(QStringLiteral("qrc:/qml/App.qml")));
    if (engine.rootObjects().isEmpty())
        return 1;
    if (!parser.isSet(desktopOption))
        Q_EMIT pantryBus.openRequested(start, parser.isSet(settingsOption));
    return app.exec();
}
