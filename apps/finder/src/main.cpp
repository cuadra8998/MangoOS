// SPDX-License-Identifier: GPL-3.0-or-later
// MangoOS Finder - a macOS 26 Finder built on KDE's file libraries (KIO).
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

#include "finderbus.h"
#include "finderhost.h"
#include "foldermodel.h"
#include "localdrop.h"
#include "wallpaperink.h"
#include "placesmodel.h"
#include "thumbnails.h"

#include <sys/prctl.h>

// SIGTERM/SIGINT/SIGHUP arrive here and are handed to the event loop, so
// Finder can fade the desktop out before it goes.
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
    // The process is called "Pantry" (MangoOS's Finder; the fruit theme), as
    // macOS names Finder's (Activity Monitor, top, ps).
    prctl(PR_SET_NAME, "Pantry", 0, 0, 0);
    app.setApplicationName(QStringLiteral("mangoos-finder"));
    app.setApplicationDisplayName(QStringLiteral("Pantry"));
    app.setOrganizationDomain(QStringLiteral("mangoos.org"));
    app.setDesktopFileName(QStringLiteral("org.mangoos.Finder"));
    QQuickStyle::setStyle(QStringLiteral("org.kde.desktop"));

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
        if (bus.interface()->isServiceRegistered(QStringLiteral("org.mangoos.Finder"))) {
            auto call = QDBusMessage::createMethodCall(QStringLiteral("org.mangoos.Finder"), QStringLiteral("/Finder"),
                QStringLiteral("org.mangoos.Finder"), QStringLiteral("SetLocalDropMode"));
            call << mode;
            bus.call(call, QDBus::Block, 5000);
        } else {
            LocalDrop(&settings).setMode(mode);
        }
        return 0;
    }
    // Already running? Hand the request over.
    if (!bus.registerService(QStringLiteral("org.mangoos.Finder"))) {
        if (!parser.isSet(desktopOption)) {
            auto call = QDBusMessage::createMethodCall(QStringLiteral("org.mangoos.Finder"), QStringLiteral("/Finder"),
                QStringLiteral("org.mangoos.Finder"), parser.isSet(settingsOption) ? QStringLiteral("ShowSettings") : QStringLiteral("OpenWindow"));
            if (!parser.isSet(settingsOption))
                call << start.toString();
            bus.call(call, QDBus::Block, 5000);
        }
        return 0;
    }
    app.setQuitOnLastWindowClosed(false);
    FinderBus finderBus;
    bus.registerObject(QStringLiteral("/Finder"), &finderBus, QDBusConnection::ExportScriptableSlots);
    // Take FileManager1 when nobody else has it (Nautilus may own it).
    if (bus.registerService(QStringLiteral("org.freedesktop.FileManager1")))
        bus.registerObject(QStringLiteral("/org/freedesktop/FileManager1"), new FileManagerBus(&finderBus),
                           QDBusConnection::ExportScriptableSlots);

    // Quitting: let QML fade the desktop out, but never hang on it.
    QObject::connect(&finderBus, &FinderBus::quitRequested, &app, [] {
        QTimer::singleShot(1500, qApp, &QCoreApplication::quit);
    });
    if (::socketpair(AF_UNIX, SOCK_STREAM, 0, s_signalPipe) == 0) {
        auto *notifier = new QSocketNotifier(s_signalPipe[0], QSocketNotifier::Read, &app);
        QObject::connect(notifier, &QSocketNotifier::activated, &app, [&finderBus] {
            char c;
            [[maybe_unused]] auto n = ::read(s_signalPipe[0], &c, 1);
            Q_EMIT finderBus.quitRequested();
        });
        struct sigaction action = {};
        action.sa_handler = onSignal;
        sigemptyset(&action.sa_mask);
        action.sa_flags = SA_RESTART;
        for (int sig : {SIGTERM, SIGINT, SIGHUP})
            sigaction(sig, &action, nullptr);
    }

    qmlRegisterType<FolderModel>("org.mangoos.finder", 1, 0, "FolderModel");
    QQmlApplicationEngine engine;
    FinderHost host(QUrl{});
    PlacesModel places;
    // LocalDrop (AirDrop on LocalSend): its visibility is applied at login.
    QSettings localDropSettings(QStandardPaths::writableLocation(QStandardPaths::ConfigLocation) + QStringLiteral("/mangoosrc"), QSettings::IniFormat);
    LocalDrop localDrop(&localDropSettings);
    localDrop.applyAtLogin();
    QObject::connect(&finderBus, &FinderBus::localDropModeRequested, &localDrop, &LocalDrop::setMode);
    engine.addImageProvider(QStringLiteral("thumb"), new ThumbnailProvider);
    engine.rootContext()->setContextProperty(QStringLiteral("host"), &host);
    engine.rootContext()->setContextProperty(QStringLiteral("places"), &places);
    engine.rootContext()->setContextProperty(QStringLiteral("localDrop"), &localDrop);
    WallpaperInk wallpaper;
    engine.rootContext()->setContextProperty(QStringLiteral("wallpaper"), &wallpaper);
    engine.rootContext()->setContextProperty(QStringLiteral("finderBus"), &finderBus);
    engine.load(QUrl(QStringLiteral("qrc:/qml/App.qml")));
    if (engine.rootObjects().isEmpty())
        return 1;
    if (!parser.isSet(desktopOption))
        Q_EMIT finderBus.openRequested(start, parser.isSet(settingsOption));
    return app.exec();
}
