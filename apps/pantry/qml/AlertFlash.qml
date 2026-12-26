// SPDX-License-Identifier: GPL-3.0-or-later
// macOS's "flash the screen when an alert sound occurs": a white veil over
// the whole screen that fades in and out (0.33 s). An overlay layer that
// takes no clicks or keys, shown only while it flashes.
import QtQuick
import QtQuick.Window
import org.kde.layershell as LayerShell

Window {
    id: veil
    visible: false
    color: "transparent"
    transientParent: null
    flags: Qt.FramelessWindowHint | Qt.WindowTransparentForInput
    title: qsTr("Alert")
    LayerShell.Window.scope: "mangoos-alert-flash"
    LayerShell.Window.layer: LayerShell.Window.LayerOverlay
    LayerShell.Window.anchors: LayerShell.Window.AnchorTop | LayerShell.Window.AnchorBottom
        | LayerShell.Window.AnchorLeft | LayerShell.Window.AnchorRight
    LayerShell.Window.exclusionZone: -1
    LayerShell.Window.keyboardInteractivity: LayerShell.Window.KeyboardInteractivityNone

    function flash() { run.restart(); }

    Rectangle { id: fill; anchors.fill: parent; color: "white"; opacity: 0 }
    SequentialAnimation {
        id: run
        ScriptAction { script: { fill.opacity = 0; veil.visible = true; } }
        NumberAnimation { target: fill; property: "opacity"; to: 0.5; duration: 70; easing.type: Easing.OutQuad }
        NumberAnimation { target: fill; property: "opacity"; to: 0; duration: 260; easing.type: Easing.InQuad }
        ScriptAction { script: veil.visible = false }
    }
}
