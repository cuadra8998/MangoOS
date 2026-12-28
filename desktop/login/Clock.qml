// SPDX-License-Identifier: GPL-3.0-or-later
// MangoOS login screen clock: replaces Breeze's Clock for the login screen
// only (see build/login-greeter.py), so it matches the lock screen - the
// date and a large time near the top, as on macOS. The login screen places
// its clock just above the user; this one moves itself to the top.
import QtQuick
import QtQuick.Window

Item {
    id: root
    implicitWidth: clock.implicitWidth
    implicitHeight: clock.implicitHeight
    // As Breeze's clock has it.
    readonly property bool softwareRendering: GraphicsInfo.api === GraphicsInfo.Software

    MangoClock {
        id: clock
        // The lock screen's size and place (LockScreenUi.qml), in 1500-tall units.
        timeSize: Math.round((root.Window.height || 1080) * 213 / 1500)
    }
    // Where the lock screen puts it: 135 units from the top.
    transform: Translate { y: Math.round((root.Window.height || 1080) * 135 / 1500) - root.y }

    Component.onCompleted: {
        // The login screen draws a shadow copy where it placed the clock;
        // this clock has moved, and macOS's has no shadow.
        if (root["shadow"]) root["shadow"].visible = false;
    }
}
