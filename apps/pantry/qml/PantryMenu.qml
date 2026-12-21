// SPDX-License-Identifier: GPL-3.0-or-later
// A macOS 26 menu: compact, rounded and translucent. Drawn inside Pantry's
// window (separate popup windows land in a fixed place here, not at the
// pointer, and KWin gives them no glass). So the glass is made here: what
// lies under the menu in the window is blurred behind it, and where the
// window itself is see-through, KWin's glass shows (MenuGlass).
import QtQuick
import QtQuick.Controls as QQC2
import QtQuick.Effects
import QtQuick.Templates as T
import QtQuick.Window

QQC2.Menu {
    id: menu
    popupType: T.Popup.Item
    padding: 4
    overlap: 4
    cascade: true
    delegate: PantryMenuItem {}

    // A picture of the window under the menu, taken just before it shows
    // (the menu stays hidden until then, about one frame).
    property bool ready: false
    function takeSnapshot() {
        ready = false;
        if (!background || !background.ownGlass || !background.capture.sourceItem) { ready = true; return; }
        // Once the menu has its place and size in the window.
        Qt.callLater(() => { background.place(); background.capture.scheduleUpdate(); });
        safety.restart();
    }
    Timer { id: safety; interval: 150; onTriggered: menu.ready = true }
    onAboutToShow: takeSnapshot()
    onClosed: { ready = false; MenuGlass.remove(menu); }
    onOpened: { background.place(); MenuGlass.add(menu); }
    Binding { target: menu.contentItem; property: "opacity"; value: menu.ready ? 1 : 0 }

    // macOS 26's menu glass (measured from a recording): a near-black tint
    // at about half strength over a strong blur, so what's behind shows
    // through as colour; a 22% white rim; 10-point corners.
    background: Item {
        id: back
        readonly property var hostWindow: Window.window
        readonly property alias capture: picture
        // On the desktop the wallpaper lies behind, and KWin's glass (as
        // behind About This Mac) does the blur; in a window, the menu's own.
        readonly property bool ownGlass: !!hostWindow && hostWindow.objectName !== "pantryDesktop"
        readonly property real radius: 10
        property point at: Qt.point(0, 0)
        function place() { at = mapToItem(null, 0, 0); }
        implicitWidth: 170
        opacity: menu.ready ? 1 : 0
        onWidthChanged: MenuGlass.moved()
        onHeightChanged: MenuGlass.moved()
        onXChanged: place()
        onYChanged: place()

        Item {
            anchors.fill: parent
            visible: back.ownGlass
            layer.enabled: visible
            layer.effect: MultiEffect {
                maskEnabled: true
                maskSource: shape
                maskThresholdMin: 0.5
                maskSpreadAtMin: 1
            }
            // Where the window is see-through, the blur would be too: a
            // solid base keeps anything behind the menu from showing sharp.
            Rectangle {
                anchors.fill: parent
                color: Ink.dark ? "#1d1e20" : "#ececee"
            }
            ShaderEffectSource {
                id: picture
                // The whole window's content (the menu itself hidden while
                // captured), lined up so the part under the menu is behind it.
                x: -back.at.x; y: -back.at.y
                width: back.hostWindow ? back.hostWindow.width : 0
                height: back.hostWindow ? back.hostWindow.height : 0
                sourceItem: back.ownGlass ? back.hostWindow.contentItem : null
                recursive: true
                live: false
                visible: false
                onScheduledUpdateCompleted: menu.ready = true
            }
            MultiEffect {
                x: picture.x; y: picture.y
                width: picture.width; height: picture.height
                source: picture
                autoPaddingEnabled: false
                blurEnabled: true
                blur: 1
                blurMax: 64
                saturation: 0.35
            }
        }
        Item {
            id: shape
            anchors.fill: parent
            visible: false
            layer.enabled: true
            Rectangle { anchors.fill: parent; radius: back.radius; antialiasing: true }
        }
        Rectangle {
            anchors.fill: parent
            radius: back.radius
            color: Ink.dark ? Qt.rgba(0.08, 0.08, 0.09, 0.5) : Qt.rgba(0.97, 0.97, 0.98, 0.6)
            border.width: 1
            border.color: Ink.dark ? Qt.rgba(1, 1, 1, 0.22) : Qt.rgba(0, 0, 0, 0.12)
            antialiasing: true
        }
    }
    onXChanged: { MenuGlass.moved(); background.place(); }
    onYChanged: { MenuGlass.moved(); background.place(); }
    Component.onDestruction: MenuGlass.remove(menu)
}
