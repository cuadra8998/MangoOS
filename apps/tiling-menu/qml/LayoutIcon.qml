// SPDX-License-Identifier: GPL-3.0-or-later
// MangoOS: a window tiling symbol from macOS 26's green-button menu: a
// rounded screen outline with the window's place filled in, and the other
// windows' places (Fill & Arrange) in a dimmer fill. Traced from Apple's
// menu at 2.15 px per point: 23.3 x 18.6 pt, a 1.4 pt outline, tiles 1.25 pt
// inside it and 1.2 pt apart.
import QtQuick

Item {
    id: icon
    // Tiles in fractions of the screen: [{x, y, w, h, main}]
    property var tiles: []
    property color ink: "white"
    property color frame: ink
    property color dim: Qt.rgba(1, 1, 1, 0.26)
    property real stroke: 1.4
    property real radius: 3.2
    width: 23.3
    height: 18.6

    readonly property real inset: stroke + 1.25
    readonly property real gap: 1.2

    Rectangle {
        anchors.fill: parent
        radius: icon.radius
        color: "transparent"
        border.width: icon.stroke
        border.color: icon.frame
        antialiasing: true
    }
    Repeater {
        model: icon.tiles
        Rectangle {
            readonly property real areaW: icon.width - 2 * icon.inset
            readonly property real areaH: icon.height - 2 * icon.inset
            x: icon.inset + modelData.x * areaW + (modelData.x > 0 ? icon.gap / 2 : 0)
            y: icon.inset + modelData.y * areaH + (modelData.y > 0 ? icon.gap / 2 : 0)
            width: modelData.w * areaW - (modelData.x > 0 ? icon.gap / 2 : 0) - (modelData.x + modelData.w < 1 ? icon.gap / 2 : 0)
            height: modelData.h * areaH - (modelData.y > 0 ? icon.gap / 2 : 0) - (modelData.y + modelData.h < 1 ? icon.gap / 2 : 0)
            radius: 1
            color: modelData.main === false ? icon.dim : icon.ink
            antialiasing: true
        }
    }
}
