// SPDX-License-Identifier: GPL-3.0-or-later
// "“App” would like to use your current location." (macOS: Don't Allow,
// Allow; Apple's Mac User Guide). MangoOS's alert panel, the app's icon,
// placed as macOS places alerts. An overlay that takes clicks only on the
// alert, like "The window is not responding". Shown while the agent asks.
import QtQuick
import QtQuick.Window
import org.kde.layershell as LayerShell
import org.kde.mac.tahoe.launcher as NativeGlass

Window {
    id: win
    title: qsTr("Location Services")
    color: "transparent"
    width: Screen.width
    height: Screen.height
    visible: agent.asking
    LayerShell.Window.scope: "mangoos-alert"
    LayerShell.Window.layer: LayerShell.Window.LayerOverlay
    LayerShell.Window.anchors: LayerShell.Window.AnchorTop | LayerShell.Window.AnchorBottom
                               | LayerShell.Window.AnchorLeft | LayerShell.Window.AnchorRight
    LayerShell.Window.exclusionZone: -1
    LayerShell.Window.keyboardInteractivity: LayerShell.Window.KeyboardInteractivityOnDemand
    LayerShell.Window.activateOnShow: true
    onVisibleChanged: if (visible) { alert.x = Math.round((width - alert.width) / 2); alert.y = Math.round(height * 0.28); requestActivate(); alert.forceActiveFocus(); }

    NativeGlass.ControlGlass {
        window: win
        maskWindow: true
        surfaces: [{ x: alert.x, y: alert.y, width: alert.width, height: alert.height, radius: 26 }]
    }

    MacAlert {
        id: alert
        width: implicitWidth
        height: implicitHeight
        focus: true
        icon: agent.appIcon
        title: qsTr("“%1” would like to use your current location.").arg(agent.appName)
        message: qsTr("You can change this later in System Settings, Privacy & Security, Location Services.")
        buttons: [{ text: qsTr("Don’t Allow") }, { text: qsTr("Allow"), primary: true }]
        onClicked: index => agent.answer(index === 1)
        onDragged: (dx, dy) => {
            x = Math.max(0, Math.min(win.width - width, x + dx));
            y = Math.max(0, Math.min(win.height - height, y + dy));
        }
        Keys.onReturnPressed: agent.answer(true)
        Keys.onEnterPressed: agent.answer(true)
        Keys.onEscapePressed: agent.answer(false)
    }
}
