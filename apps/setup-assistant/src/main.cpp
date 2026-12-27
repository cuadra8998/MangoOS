// SPDX-License-Identifier: GPL-3.0-or-later
// MangoOS Setup Assistant: macOS's first-start setup, before anyone has an
// account. It fills the screen in its own session (mangoos-setup), walks
// through the screens, then makes the account and logs the new user in.
//
//   mangoos-setup-assistant            the real thing (full screen)
//   mangoos-setup-assistant --test     in a window; finishing only prints the choices
//   mangoos-setup-assistant --shot PAGE FILE [--dark]
//                                      draw one screen at 1440x900 and save it
//                                      (to lay it over macOS's for comparison)
//   mangoos-setup-assistant --recovery [--test]
//                                      MangoOS Recovery (the USB stick): Language,
//                                      then Install MangoOS, Firefox, Disk Utility
//                                      and Terminal
//   mangoos-setup-assistant --frames DIR
//                                      run as --test, saving a frame every 100 ms
//                                      for 5 s (to check the animations)
#include "networkagent.h"
#include "recovery.h"
#include "setup.h"

#include <QCommandLineParser>
#include <QFontDatabase>
#include <QApplication>
#include <QQmlApplicationEngine>
#include <QQmlContext>
#include <QQuickStyle>
#include <QQuickWindow>
#include <QTimer>

int main(int argc, char *argv[])
{
    // A widgets app for Recovery's menus: real menus, drawn by MangoOS's
    // style on KWin's glass, as every app's.
    QApplication app(argc, argv);
    app.setApplicationName(QStringLiteral("mangoos-setup-assistant"));

    QCommandLineParser args;
    QCommandLineOption test(QStringLiteral("test"));
    QCommandLineOption shot(QStringLiteral("shot"), {}, QStringLiteral("page"));
    QCommandLineOption dark(QStringLiteral("dark"));
    QCommandLineOption frames(QStringLiteral("frames"), {}, QStringLiteral("dir"));
    QCommandLineOption recoveryMode(QStringLiteral("recovery"));
    args.addOptions({test, shot, dark, frames, recoveryMode});
    args.addPositionalArgument(QStringLiteral("file"), {});
    args.process(app);
    // Recovery sets no display name, so Qt adds none to its windows' titles
    // ("Installer Log", as macOS, not "Installer Log — Recovery").
    if (args.isSet(recoveryMode)) {
        app.setDesktopFileName(QStringLiteral("org.mangoos.Recovery"));
    } else {
        app.setApplicationDisplayName(QStringLiteral("Setup Assistant"));
        app.setDesktopFileName(QStringLiteral("org.mangoos.SetupAssistant"));
    }

    QQuickStyle::setStyle(QStringLiteral("Basic"));
    const bool windowed = args.isSet(test) || args.isSet(shot) || args.isSet(frames);
    Setup setup(windowed);
    Recovery recovery(args.isSet(test) || args.isSet(shot));
    // Recovery's Wi-Fi passwords (only on the USB stick: in --test the
    // system's own agent answers).
    NetworkAgent network;
    QObject::connect(&network, &NetworkAgent::logLine, &recovery, &Recovery::addLog);
    if (args.isSet(recoveryMode) && !windowed)
        network.start();
    QQmlApplicationEngine engine;   // after them: it goes first at exit
    engine.rootContext()->setContextProperty(QStringLiteral("setup"), &setup);
    engine.rootContext()->setContextProperty(QStringLiteral("recovery"), &recovery);
    engine.rootContext()->setContextProperty(QStringLiteral("network"), &network);
    engine.rootContext()->setContextProperty(QStringLiteral("windowed"), windowed);
    engine.rootContext()->setContextProperty(QStringLiteral("shotPage"), args.value(shot));
    engine.rootContext()->setContextProperty(QStringLiteral("startDark"), args.isSet(dark));
    engine.load(QUrl(args.isSet(recoveryMode) ? QStringLiteral("qrc:/qml/RecoveryMain.qml") : QStringLiteral("qrc:/qml/Main.qml")));
    if (engine.rootObjects().isEmpty())
        return 1;

    if (args.isSet(shot)) {
        auto *window = qobject_cast<QQuickWindow *>(engine.rootObjects().first());
        const QString file = args.positionalArguments().value(0, QStringLiteral("shot.png"));
        // MANGOOS_SHOT_SIZE=WxH: the screen size to draw at (for overlays).
        const QStringList size = qEnvironmentVariable("MANGOOS_SHOT_SIZE").split(QLatin1Char('x'));
        if (size.size() == 2)
            window->resize(size[0].toInt(), size[1].toInt());
        // Let the screen settle (pictures load, animations end), then save it.
        QTimer::singleShot(2500, &app, [window, file] {
            window->grabWindow().save(file);
            // Other windows open then (Recovery's log): FILE-1.png and on.
            int n = 0;
            for (QWindow *w : QGuiApplication::topLevelWindows())
                if (auto *q = qobject_cast<QQuickWindow *>(w); q && q != window && q->isVisible())
                    q->grabWindow().save(QString(file).replace(QStringLiteral(".png"), QStringLiteral("-%1.png").arg(++n)));
            QApplication::quit();
        });
    }
    if (args.isSet(frames)) {
        auto *window = qobject_cast<QQuickWindow *>(engine.rootObjects().first());
        const QString dir = args.value(frames);
        auto *timer = new QTimer(&app);
        auto *n = new int(0);
        QObject::connect(timer, &QTimer::timeout, &app, [window, dir, n] {
            window->grabWindow().save(QStringLiteral("%1/f%2.png").arg(dir).arg(*n, 3, 10, QLatin1Char('0')));
            if (++*n >= 50)
                QApplication::quit();
        });
        timer->start(100);
    }
    return app.exec();
}
