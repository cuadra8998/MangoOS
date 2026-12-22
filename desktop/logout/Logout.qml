// SPDX-License-Identifier: GPL-2.0-or-later
// MangoOS: macOS 26's Shut Down / Restart / Log Out alert for Plasma's logout
// prompt. Plasma draws it from the desktop shell package
// (contents/logout/Logout.qml), which MangoOS replaces with this file (see
// build/build.sh). It keeps the interface of Plasma's own
// Logout.qml (the signals and the greeter's sdtype, ShutdownType and
// softwareUpdatePending) and draws MangoOS's alert panel
// (/usr/share/mangoos/alert/MacAlert.qml) on the otherwise clear screen.
//   Shut Down (and the power key): "Are you sure you want to shut down your
//     computer now?", Reopen windows when logging in, Shut Down, Restart,
//     Sleep, Cancel.
//   Restart / Log Out: macOS's question and its 60-second countdown, the
//     action and Cancel.
// "Reopen windows when logging in" is Plasma's "restore previous session".
import QtQuick
import QtQuick.Window
import QtCore
import org.kde.kirigami as Kirigami
import "file:///usr/share/mangoos/alert"
import org.kde.mac.tahoe.launcher as NativeGlass

Item {
    id: root

    // ---- Plasma's logout interface ----
    signal logoutRequested()
    signal haltRequested()
    signal haltUpdateRequested()
    signal suspendRequested(int spdMethod)
    signal rebootRequested()
    signal rebootRequested2(int opt)
    signal rebootUpdateRequested()
    signal cancelRequested()
    signal lockScreenRequested()
    signal cancelSoftwareUpdateRequested()
    function sleepRequested() { root.suspendRequested(2); }
    function hibernateRequested() { root.suspendRequested(4); }

    readonly property bool restart: sdtype === ShutdownType.ShutdownTypeReboot
    readonly property bool logOut: sdtype === ShutdownType.ShutdownTypeNone
    function shutDown() { softwareUpdatePending ? root.haltUpdateRequested() : root.haltRequested(); }
    function reboot() { softwareUpdatePending ? root.rebootUpdateRequested() : root.rebootRequested(); }

    // macOS counts down a minute before restarting or logging out.
    property int remaining: 60
    Timer {
        running: root.restart || root.logOut
        interval: 1000
        repeat: true
        onTriggered: {
            root.remaining -= 1;
            if (root.remaining <= 0) { stop(); alert.clicked(0); }
        }
    }

    Settings {
        id: session
        location: StandardPaths.writableLocation(StandardPaths.ConfigLocation) + "/ksmserverrc"
        category: "General"
        property string loginMode: "restorePreviousLogout"
    }

    // The glass behind the alert. The overlay covers the screen, which KWin's
    // glass skips, so it asks for just the alert's shape, as About This
    // Computer does.
    NativeGlass.ControlGlass {
        window: root.Window.window
        maskWindow: false
        surfaces: [{ x: alert.x, y: alert.y, width: alert.width, height: alert.height, radius: 26 }]
    }

    MacAlert {
        id: alert
        width: implicitWidth
        height: implicitHeight
        // Starts top-centred; dragging moves it (and its glass) within the screen.
        x: Math.round((root.width - width) / 2)
        y: Math.round(root.height * 0.28)
        onDragged: (dx, dy) => {
            x = Math.max(0, Math.min(root.width - width, x + dx));
            y = Math.max(0, Math.min(root.height - height, y + dy));
        }
        focus: true
        icon: "system-shutdown-symbolic"
        iconDisc: true
        title: root.restart ? i18nd("plasma_lookandfeel_org.kde.lookandfeel", "Are you sure you want to restart your computer now?")
            : root.logOut ? i18nd("plasma_lookandfeel_org.kde.lookandfeel", "Are you sure you want to quit all applications and log out now?")
            : i18nd("plasma_lookandfeel_org.kde.lookandfeel", "Are you sure you want to shut down your computer now?")
        message: root.restart ? i18nd("plasma_lookandfeel_org.kde.lookandfeel", "If you do nothing, the computer will restart automatically in %1 seconds.", root.remaining)
            : root.logOut ? i18nd("plasma_lookandfeel_org.kde.lookandfeel", "If you do nothing, you will be logged out automatically in %1 seconds.", root.remaining)
            : ""
        checkText: i18nd("plasma_lookandfeel_org.kde.lookandfeel", "Reopen windows when logging in")
        checked: session.loginMode !== "emptySession"
        onCheckedChanged: session.loginMode = checked ? "restorePreviousLogout" : "emptySession"
        buttons: root.restart ? [{ text: i18nd("plasma_lookandfeel_org.kde.lookandfeel", "Restart"), primary: true },
                                 { text: i18nd("plasma_lookandfeel_org.kde.lookandfeel", "Cancel") }]
            : root.logOut ? [{ text: i18nd("plasma_lookandfeel_org.kde.lookandfeel", "Log Out"), primary: true },
                             { text: i18nd("plasma_lookandfeel_org.kde.lookandfeel", "Cancel") }]
            : [{ text: i18nd("plasma_lookandfeel_org.kde.lookandfeel", "Shut Down"), primary: true },
               { text: i18nd("plasma_lookandfeel_org.kde.lookandfeel", "Restart") },
               { text: i18nd("plasma_lookandfeel_org.kde.lookandfeel", "Sleep") },
               { text: i18nd("plasma_lookandfeel_org.kde.lookandfeel", "Cancel") }]
        onClicked: index => {
            const last = index === buttons.length - 1;
            if (last) { root.cancelRequested(); return; }
            if (root.restart) root.reboot();
            else if (root.logOut) root.logoutRequested();
            else if (index === 0) root.shutDown();
            else if (index === 1) root.reboot();
            else root.sleepRequested();
        }
        Keys.onReturnPressed: alert.clicked(0)
        Keys.onEnterPressed: alert.clicked(0)
        Keys.onEscapePressed: root.cancelRequested()
    }
}
