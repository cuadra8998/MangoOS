// SPDX-License-Identifier: GPL-3.0-or-later
// MangoOS System Settings: one macOS-style settings app for the whole system.
#include "fingerid.h"
#include "windowbuttons.h"
#include "modulehost.h"
#include "settingsbus.h"

#include <KLocalizedContext>
#include <KLocalizedString>

#include <QApplication>
#include <QDBusConnection>
#include <QDBusMessage>
#include <QIcon>
#include <QQmlComponent>
#include <QQmlContext>
#include <QQmlEngine>
#include <QQuickStyle>
#include <QQuickWindow>

#include <sys/prctl.h>

int main(int argc, char *argv[])
{
    QApplication app(argc, argv);
    // The process is called "System Settings", as on macOS (Activity Monitor, top, ps).
    prctl(PR_SET_NAME, "System Settings", 0, 0, 0);
    app.setApplicationName(QStringLiteral("mangoos-system-settings"));
    app.setApplicationDisplayName(QStringLiteral("System Settings"));
    app.setDesktopFileName(QStringLiteral("org.mangoos.SystemSettings"));
    app.setWindowIcon(QIcon::fromTheme(QStringLiteral("systemsettings")));
    KLocalizedString::setApplicationDomain("mangoos-system-settings");
    // Already open? Show the page there and leave.
    const QString page = app.arguments().value(1);
    QDBusConnection bus = QDBusConnection::sessionBus();
    if (!bus.registerService(QStringLiteral("org.mangoos.SystemSettings"))) {
        auto call = QDBusMessage::createMethodCall(QStringLiteral("org.mangoos.SystemSettings"), QStringLiteral("/SystemSettings"),
                                                   QStringLiteral("org.mangoos.SystemSettings"), QStringLiteral("ShowPage"));
        call << page;
        bus.call(call, QDBus::Block, 5000);
        return 0;
    }
    SettingsBus settingsBus;
    bus.registerObject(QStringLiteral("/SystemSettings"), &settingsBus, QDBusConnection::ExportScriptableSlots);

    if (qEnvironmentVariableIsEmpty("QT_QUICK_CONTROLS_STYLE"))
        QQuickStyle::setStyle(QStringLiteral("org.kde.desktop"));

    // KDE settings pages are created in our engine so they can be embedded.
    auto engine = std::make_shared<QQmlEngine>();
    engine->rootContext()->setContextObject(new KLocalizedContext(engine.get()));
    ModuleHost host(engine);
    engine->rootContext()->setContextProperty(QStringLiteral("moduleHost"), &host);
    engine->rootContext()->setContextProperty(QStringLiteral("startPage"), page);
    engine->rootContext()->setContextProperty(QStringLiteral("settingsBus"), &settingsBus);
    FingerId fingerId;
    fingerId.refresh();   // (the sidebar: FingerID & Password, or Login Password without a reader)
    WindowButtons windowButtons;
    engine->rootContext()->setContextProperty(QStringLiteral("windowButtons"), &windowButtons);
    engine->rootContext()->setContextProperty(QStringLiteral("fingerId"), &fingerId);

    QQmlComponent component(engine.get(), QUrl(QStringLiteral("qrc:/qml/Main.qml")));
    QObject *root = component.create();
    if (!root) {
        qCritical().noquote() << component.errorString();
        return 1;
    }
    QObject::connect(engine.get(), &QQmlEngine::quit, &app, &QApplication::quit);
    const int rc = app.exec();
    delete root;
    return rc;
}
