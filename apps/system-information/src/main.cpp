// SPDX-License-Identifier: GPL-3.0-or-later
// MangoOS System Information: macOS 26's System Report for this computer.
#include "windowbuttons.h"
#include "reports.h"

#include <QApplication>
#include <QIcon>
#include <QQmlApplicationEngine>
#include <QQmlContext>
#include <QQuickStyle>
#include <QQuickWindow>

#include <sys/prctl.h>

int main(int argc, char *argv[])
{
    QQuickWindow::setDefaultAlphaBuffer(true);
    QApplication app(argc, argv);
    // The process is called "System Information", as on macOS.
    prctl(PR_SET_NAME, "System Informat", 0, 0, 0);
    app.setApplicationName(QStringLiteral("mangoos-system-information"));
    app.setApplicationDisplayName(QStringLiteral("System Information"));
    app.setDesktopFileName(QStringLiteral("org.mangoos.SystemInformation"));
    app.setWindowIcon(QIcon::fromTheme(QStringLiteral("org.mangoos.SystemInformation")));
    if (qEnvironmentVariableIsEmpty("QT_QUICK_CONTROLS_STYLE"))
        QQuickStyle::setStyle(QStringLiteral("org.kde.desktop"));

    Reports reports;
    WindowButtons windowButtons;
    QQmlApplicationEngine engine;
    engine.rootContext()->setContextProperty(QStringLiteral("reports"), &reports);
    engine.rootContext()->setContextProperty(QStringLiteral("windowButtons"), &windowButtons);
    engine.rootContext()->setContextProperty(QStringLiteral("startSection"), app.arguments().value(1));
    engine.load(QUrl(QStringLiteral("qrc:/qml/Main.qml")));
    if (engine.rootObjects().isEmpty())
        return 1;
    return app.exec();
}
