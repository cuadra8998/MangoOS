// SPDX-License-Identifier: GPL-3.0-or-later
// "The window is not responding" (macOS 26): the warning sign with the app's
// icon, Reopen (default), Close, Keep Waiting. Return reopens, Escape waits.
// An overlay over the whole screen, like the logout screen, so it neither
// shows in the dock nor takes over the menu bar; it takes clicks only on the
// alert itself (the glass shape), so the rest of the screen still works.
// Held and dragged, the alert moves, as macOS alerts do; it asks for About
// This Computer's glass behind its shape, as the Shut Down alert does.
import QtQuick
import QtQuick.Window
import org.kde.layershell as LayerShell
import org.kde.mac.tahoe.launcher as NativeGlass

Window {
    id: win
    title: qsTr("Not Responding")
    color: "transparent"
    width: Screen.width
    height: Screen.height
    LayerShell.Window.scope: "mangoos-alert"
    LayerShell.Window.layer: LayerShell.Window.LayerOverlay
    LayerShell.Window.anchors: LayerShell.Window.AnchorTop | LayerShell.Window.AnchorBottom
                               | LayerShell.Window.AnchorLeft | LayerShell.Window.AnchorRight
    LayerShell.Window.exclusionZone: -1
    LayerShell.Window.keyboardInteractivity: LayerShell.Window.KeyboardInteractivityOnDemand
    LayerShell.Window.activateOnShow: true
    Component.onCompleted: { visible = true; requestActivate(); }

    NativeGlass.ControlGlass {
        window: win
        // Clicks land only on the alert's shape; elsewhere they pass through.
        maskWindow: true
        surfaces: [{ x: alert.x, y: alert.y, width: alert.width, height: alert.height, radius: 26 }]
    }

    MacAlert {
        id: alert
        width: implicitWidth
        height: implicitHeight
        // Top-centred, a little above the middle, as macOS places alerts.
        x: Math.round((win.width - width) / 2)
        y: Math.round(win.height * 0.28)
        focus: true
        icon: "caution"
        badge: appBadge
        title: qsTr("The window is not responding")
        message: qsTr("You can reopen or close the window or keep waiting.")
        buttons: (canReopen ? [{ text: qsTr("Reopen"), primary: true }] : [])
            .concat([{ text: qsTr("Close"), primary: !canReopen }, { text: qsTr("Keep Waiting") }])
        onClicked: index => {
            const which = buttons[index].text;
            if (which === qsTr("Reopen")) actions.reopen();
            else if (which === qsTr("Close")) actions.close();
            else actions.wait();
        }
        onDragged: (dx, dy) => {
            x = Math.max(0, Math.min(win.width - width, x + dx));
            y = Math.max(0, Math.min(win.height - height, y + dy));
        }
        Keys.onReturnPressed: canReopen ? actions.reopen() : actions.close()
        Keys.onEnterPressed: canReopen ? actions.reopen() : actions.close()
        Keys.onEscapePressed: actions.wait()
    }
}
