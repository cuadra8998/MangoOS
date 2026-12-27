// SPDX-License-Identifier: GPL-3.0-or-later
// MangoOS's Wi-Fi password prompt on the desktop, as macOS asks: "The Wi-Fi
// network “Name” requires a WPA2 password." Started with Plasma (after its
// network module), it is NetworkManager's first-asked agent for Wi-Fi
// passwords, so Plasma's KDE password window doesn't come up for them (see
// apps/setup-assistant/src/networkagent.h, shared with Recovery).
//   mangoos-wifi-agent              the agent
//   mangoos-wifi-agent --test KIND [FILE]  just the prompt, for checks (wpa,
//                                   wep, enterprise, wrong); with FILE, a
//                                   picture of it (QT_QPA_PLATFORM=offscreen)
#include <QCommandLineParser>
#include <QGuiApplication>
#include <QIcon>
#include <QQmlApplicationEngine>
#include <QQmlContext>
#include <QQuickWindow>
#include <QTimer>
#include "networkagent.h"

int main(int argc, char **argv)
{
    QGuiApplication app(argc, argv);
    app.setApplicationName(QStringLiteral("mangoos-wifi-agent"));
    app.setDesktopFileName(QStringLiteral("org.mangoos.WifiAgent"));
    app.setQuitOnLastWindowClosed(false);

    QCommandLineParser args;
    QCommandLineOption test(QStringLiteral("test"), {}, QStringLiteral("kind"));
    args.addOption(test);
    args.process(app);

    NetworkAgent network;
    network.setDesktop(true);
    QObject::connect(&network, &NetworkAgent::logLine, [](const QString &level, const QString &text) {
        qInfo().noquote() << level << text;
    });

    QQmlApplicationEngine engine;
    engine.rootContext()->setContextProperty(QStringLiteral("network"), &network);
    engine.rootContext()->setContextProperty(QStringLiteral("testMode"), args.isSet(test));
    engine.load(QUrl(QStringLiteral("qrc:/qml/WifiPassword.qml")));
    if (engine.rootObjects().isEmpty())
        return 1;

    if (args.isSet(test)) {
        const QString kind = args.value(test);
        QTimer::singleShot(300, &network, [&network, kind] {
            network.simulate(kind == QLatin1String("enterprise") ? QStringLiteral("Office") : QStringLiteral("Home Network"),
                             kind == QLatin1String("wrong") ? QStringLiteral("wpa") : kind,
                             kind == QLatin1String("wrong") || kind == QLatin1String("enterprise"));
        });
        const QString file = args.positionalArguments().value(0);
        if (!file.isEmpty()) {
            auto *window = qobject_cast<QQuickWindow *>(engine.rootObjects().first());
            QTimer::singleShot(1800, &app, [window, file] {
                window->grabWindow().save(file);
                QGuiApplication::quit();
            });
        }
    } else {
        network.start();
    }
    return app.exec();
}
