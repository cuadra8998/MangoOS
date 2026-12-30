// SPDX-License-Identifier: GPL-2.0-or-later
// MangoOS Text Replacements: macOS's suggestion under a typed keyword (as in
// Messages: "bts" over "Be there soon! | ×"). The keyword's highlight is
// the app's own selection (the plugin selects it). Sizes measured off a
// macOS screenshot, in points: the bubble 22 high, its text 13 pt at the keyword's left edge, a hairline edge, a
// divider and a 23 pt × at the right; its top 2 pt under the text cursor. A
// long replacement ends in "…".
//
// One transparent overlay over the screen, as MangoOS's other overlays are;
// only the bubble takes clicks (main.cpp sets the input region), so the rest
// of the screen works as before.
import QtQuick
import QtQuick.Window
import org.kde.layershell as LayerShell

Window {
    id: win
    title: "mangoos-textreplace-bubble"
    color: "transparent"
    visible: false
    flags: Qt.FramelessWindowHint | Qt.WindowDoesNotAcceptFocus
    LayerShell.Window.scope: "mangoos-textreplace-bubble"
    LayerShell.Window.layer: LayerShell.Window.LayerOverlay
    LayerShell.Window.anchors: LayerShell.Window.AnchorTop | LayerShell.Window.AnchorBottom
                               | LayerShell.Window.AnchorLeft | LayerShell.Window.AnchorRight
    LayerShell.Window.exclusionZone: -1
    LayerShell.Window.keyboardInteractivity: LayerShell.Window.KeyboardInteractivityNone
    LayerShell.Window.activateOnShow: false

    property var info: ({})
    readonly property bool dark: !!info.dark
    // On this screen: the keyword's start (the text cursor before it), the
    // text cursor's top and height, the keyword's width.
    property real wordX: 0
    property real wordY: 0
    readonly property real caretHeight: info.height || 16
    readonly property string text: (info.text || "").replace(/\s*\n\s*/g, " ")

    function screenNamed(name) {
        for (const s of Qt.application.screens)
            if (s.name === name) return s;
        return Qt.application.screens[0];
    }

    function place() {
        if (!win.visible) return;
        bubble.setInputArea(win, card.x, card.y, card.width, card.height);
    }

    Connections {
        target: bubble
        function onShown(data) {
            const s = win.screenNamed(data.output);
            if (win.screen !== s) {
                win.visible = false;
                win.screen = s;
            }
            win.info = data;
            win.wordX = data.x - s.virtualX;
            win.wordY = data.y - s.virtualY;
            win.visible = true;
            win.place();
        }
        function onHidden() { win.visible = false; }
    }

    // The bubble: its text lined up with the keyword, just under it.
    Item {
        id: card
        x: Math.max(0, Math.min(win.width - width, Math.round(win.wordX - 7)))
        // Under the text cursor, or over it where there's no room below
        // (a box at the bottom of the screen), and always on screen.
        readonly property real below: win.wordY + win.caretHeight + 2
        y: Math.round(Math.max(0, below + height <= win.height ? below : win.wordY - height - 2))
        width: frame.width
        height: frame.height
        onXChanged: win.place()
        onYChanged: win.place()
        onWidthChanged: win.place()

        // A soft shadow, a few points wide.
        Repeater {
            model: 4
            Rectangle {
                required property int index
                x: -(index + 1)
                y: -(index + 1) + 1
                width: frame.width + 2 * (index + 1)
                height: frame.height + 2 * (index + 1)
                radius: frame.radius + index + 1
                color: "transparent"
                border.width: 1
                border.color: Qt.rgba(0, 0, 0, (win.dark ? 0.10 : 0.035) * (4 - index) / 4)
            }
        }

        Rectangle {
            id: frame
            width: label.x + label.width + 6 + 23
            height: 22
            radius: 9
            color: win.dark ? "#323234" : "#ffffff"
            border.width: 1
            border.color: win.dark ? Qt.rgba(1, 1, 1, 0.16) : Qt.rgba(0, 0, 0, 0.14)

            Text {
                id: label
                x: 7
                anchors.verticalCenter: parent.verticalCenter
                text: win.text
                textFormat: Text.PlainText   // shown as typed, "<b>" and all
                font.pixelSize: 13
                color: win.dark ? Qt.rgba(1, 1, 1, 0.88) : "#1d1d1f"
                elide: Text.ElideRight
                width: Math.min(implicitWidth, 260)   // a long replacement ends in "…"
            }
            MouseArea {   // the replacement: type it
                width: divider.x
                height: parent.height
                onClicked: bubble.accept()
            }

            Rectangle {
                id: divider
                x: label.x + label.width + 6
                y: 1
                width: 1
                height: parent.height - 2
                color: win.dark ? Qt.rgba(1, 1, 1, 0.12) : "#e9e9e9"
            }
            Item {   // ×: no thanks
                x: divider.x + 1
                width: 22
                height: parent.height
                Repeater {
                    model: [45, -45]
                    Rectangle {
                        required property int modelData
                        anchors.centerIn: parent
                        width: 9.5
                        height: 1
                        radius: 0.5
                        rotation: modelData
                        antialiasing: true
                        color: win.dark ? Qt.rgba(1, 1, 1, 0.5) : "#8a8a8a"
                    }
                }
                MouseArea {
                    anchors.fill: parent
                    onClicked: bubble.dismiss()
                }
            }
        }
    }
}
