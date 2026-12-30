// SPDX-License-Identifier: GPL-3.0-or-later
// MangoOS: the on-screen keyboard in the menu bar (2026-12-30). A click (or
// tap) shows the keyboard KWin runs (System Settings > Keyboard >
// On-Screen Keyboard picks which), even with no text box focused, and a
// click while it's up hides it. Off until System Settings > Menu Bar >
// On-Screen Keyboard turns it on.
//
// A menu bar item like Tahoe's others (its PanelButton). The glyph is a
// keyboard drawn to the menu bar's other glyphs: a rounded outline, two
// rows of keys and a space bar.
import QtQuick
import org.kde.plasma.plasmoid
import org.kde.plasma.core as PlasmaCore
import org.kde.plasma.plasma5support as P5Support
import "../../../org.kde.mac-tahoe-liquid-kde.controlcenter/contents/ui" as Controls

PlasmoidItem {
    id: root
    Plasmoid.backgroundHints: PlasmaCore.Types.NoBackground
    Plasmoid.title: i18n("On-Screen Keyboard")

    // KWin's org.kde.kwin.VirtualKeyboard: up means hide, else show.
    readonly property string kwin: "busctl --user %1 org.kde.KWin /VirtualKeyboard org.kde.kwin.VirtualKeyboard "
    readonly property string toggle: "if " + kwin.arg("get-property") + "visible | grep -q true; then "
        + kwin.arg("set-property") + "active b false; else " + kwin.arg("call") + "forceActivate; fi"
    P5Support.DataSource {
        id: run
        engine: "executable"
        onNewData: source => disconnectSource(source)
    }

    preferredRepresentation: fullRepresentation
    compactRepresentation: null
    fullRepresentation: Controls.PanelButton {
        id: button
        wallpaperTint: Plasmoid.location === PlasmaCore.Types.TopEdge
        label: i18n("On-Screen Keyboard")
        // Pressed with a finger, the keyboard mustn't take the touch.
        focusPolicy: Qt.NoFocus
        onClicked: run.connectSource(root.toggle)
        glyph: Item {
            width: 18
            height: 12.5
            Rectangle {
                anchors.fill: parent
                radius: 2.4
                color: "transparent"
                border.width: 1.3
                border.color: button.glyphColor
                antialiasing: true
            }
            // Two rows of keys, then the space bar.
            Repeater {
                model: [[6, 2.5], [6, 5.1]]
                Row {
                    required property var modelData
                    y: modelData[1]
                    x: (18 - (modelData[0] * 2.4 - 0.9)) / 2
                    spacing: 0.9
                    Repeater {
                        model: parent.modelData[0]
                        Rectangle { width: 1.5; height: 1.5; radius: 0.4; color: button.glyphColor; antialiasing: true }
                    }
                }
            }
            Rectangle {
                y: 8.1
                anchors.horizontalCenter: parent.horizontalCenter
                width: 8; height: 1.6; radius: 0.8
                color: button.glyphColor
                antialiasing: true
            }
        }
    }
    Connections { target: Plasmoid; function onActivated() { run.connectSource(root.toggle); } }
}
