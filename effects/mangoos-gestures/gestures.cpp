// SPDX-License-Identifier: GPL-2.0-or-later
// MangoOS Gestures: the trackpad's gestures as on macOS 26.
//
//   Mission Control   swipe up with three fingers       (KWin: four, too)
//   App Exposé        swipe down with three fingers     (off, as on macOS)
//   Launchpad         pinch with thumb and three fingers
//   Show Desktop      spread with thumb and three fingers
//
// Swiping left or right with three or four fingers moves between desktops
// (KWin's own), as macOS moves between full-screen apps. Notification
// Center's two-finger swipe in from the right edge is mangoos-gestures (the
// user service): libinput reports two fingers as scrolling, not a gesture.
//
// System Settings > Trackpad > More Gestures writes the choices to kwinrc,
// [Effect-mangoos_gestures]: MissionControl and AppExpose are a finger
// count (0 is off), Launchpad and ShowDesktop are on or off.
//
// An effect only to be loaded the way KWin loads its plugins; it draws nothing.

#include <effect/effect.h>
#include <effect/effecthandler.h>
#include <effect/globals.h>

#include <KConfigGroup>
#include <KSharedConfig>

#include <QAction>
#include <QDBusConnection>
#include <QDBusMessage>

#include <memory>
#include <vector>

namespace KWin
{

namespace
{
void call(const QString &service, const QString &path, const QString &iface, const QString &method, const QVariantList &args = {})
{
    QDBusMessage message = QDBusMessage::createMethodCall(service, path, iface, method);
    message.setArguments(args);
    QDBusConnection::sessionBus().send(message); // no reply wanted (KWin itself may answer)
}

void kwinShortcut(const QString &name)
{
    call(QStringLiteral("org.kde.kglobalaccel"), QStringLiteral("/component/kwin"),
         QStringLiteral("org.kde.kglobalaccel.Component"), QStringLiteral("invokeShortcut"), {name});
}
} // namespace

class GesturesEffect : public Effect
{
    Q_OBJECT
public:
    GesturesEffect()
    {
        reconfigure(ReconfigureAll);
    }
    bool isActive() const override
    {
        return false;
    }
    void reconfigure(ReconfigureFlags) override
    {
        // A gesture goes away with its action.
        m_actions.clear();
        KSharedConfig::Ptr config = KSharedConfig::openConfig(QStringLiteral("kwinrc"));
        config->reparseConfiguration();
        const KConfigGroup group = config->group(QStringLiteral("Effect-mangoos_gestures"));

        // Four fingers up is KWin's own Overview, which follows the fingers.
        const int missionControl = group.readEntry("MissionControl", 3);
        if (missionControl == 3)
            swipe(SwipeDirection::Up, 3, [] { kwinShortcut(QStringLiteral("Overview")); });
        if (group.readEntry("AppExpose", 0) == 3)
            swipe(SwipeDirection::Down, 3, [] { kwinShortcut(QStringLiteral("ExposeClass")); });
        if (group.readEntry("Launchpad", true))
            pinch(PinchDirection::Contracting, 4, [] {
                call(QStringLiteral("org.kde.plasmashell"), QStringLiteral("/PlasmaShell"),
                     QStringLiteral("org.kde.PlasmaShell"), QStringLiteral("activateLauncherMenu"));
            });
        if (group.readEntry("ShowDesktop", true))
            pinch(PinchDirection::Expanding, 4, [] { kwinShortcut(QStringLiteral("Show Desktop")); });
    }

private:
    QAction *action(std::function<void()> done)
    {
        auto action = std::make_unique<QAction>();
        connect(action.get(), &QAction::triggered, this, done);
        m_actions.push_back(std::move(action));
        return m_actions.back().get();
    }
    void swipe(SwipeDirection direction, uint fingers, std::function<void()> done)
    {
        effects->registerTouchpadSwipeShortcut(direction, fingers, action(done));
    }
    void pinch(PinchDirection direction, uint fingers, std::function<void()> done)
    {
        effects->registerTouchpadPinchShortcut(direction, fingers, action(done));
    }
    std::vector<std::unique_ptr<QAction>> m_actions;
};

KWIN_EFFECT_FACTORY(GesturesEffect, "metadata.json")

} // namespace KWin

#include "gestures.moc"
