// SPDX-License-Identifier: GPL-3.0-or-later
// Setup's buttons: a white pill with a soft shadow (Continue, Not Now...).
import QtQuick
import QtQuick.Effects

Item {
    id: pill
    property string text
    signal clicked
    implicitWidth: Math.max(131, label.implicitWidth + 30)
    implicitHeight: 36
    opacity: enabled ? 1 : 0.45

    RectangularShadow {
        anchors.fill: body
        radius: body.radius
        blur: 12
        offset.y: 1
        color: Qt.rgba(0, 0, 0, Theme.dark ? 0.35 : 0.10)
    }
    Rectangle {
        id: body
        anchors.fill: parent
        radius: height / 2
        color: area.pressed ? Qt.darker(Theme.pill, Theme.dark ? 0.8 : 1.06) : Theme.pill
        border.color: Theme.pillEdge
        border.width: Theme.dark ? 1 : 0
    }
    Text {
        id: label
        anchors.centerIn: parent
        text: pill.text
        font.family: Theme.font
        font.pixelSize: 14
        color: Theme.pillText
    }
    MouseArea {
        id: area
        anchors.fill: parent
        enabled: pill.enabled
        onClicked: pill.clicked()
    }
}
