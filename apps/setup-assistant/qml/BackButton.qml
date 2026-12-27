// SPDX-License-Identifier: GPL-3.0-or-later
// The round back button at the panel's top left.
import QtQuick
import QtQuick.Effects
import QtQuick.Shapes

Item {
    id: back
    signal clicked
    width: 36
    height: 36
    RectangularShadow {
        anchors.fill: disc
        radius: disc.radius
        blur: 14
        offset.y: 1
        color: Qt.rgba(0, 0, 0, Theme.dark ? 0.3 : 0.10)
    }
    Rectangle {
        id: disc
        anchors.fill: parent
        radius: width / 2
        color: Theme.dark ? "#1e1e1e" : "#ffffff"
        border.color: Theme.dark ? Qt.rgba(1, 1, 1, 0.14) : "transparent"
        opacity: back.enabled ? 1 : 0.4
    }
    Shape {
        anchors.centerIn: parent
        width: 8; height: 14
        opacity: back.enabled ? 1 : 0.4
        ShapePath {
            strokeColor: Theme.accent
            strokeWidth: 1.8
            fillColor: "transparent"
            capStyle: ShapePath.RoundCap
            joinStyle: ShapePath.RoundJoin
            startX: 6.5; startY: 1
            PathLine { x: 1; y: 7 }
            PathLine { x: 6.5; y: 13 }
        }
    }
    MouseArea { anchors.fill: parent; onClicked: back.clicked() }
}
