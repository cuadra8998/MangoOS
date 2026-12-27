// SPDX-License-Identifier: GPL-3.0-or-later
// A dark macOS push button (Recovery and its installer): grey, or blue as
// the default button; dimmed when it can't be used.
import QtQuick
import ".."

Item {
    id: button
    property string text
    property bool primary: false
    property bool usable: true
    property real minWidth: 85
    property int fontSize: 13
    signal clicked
    width: Math.max(minWidth, label.implicitWidth + 28)
    height: 28
    opacity: usable ? 1 : 0.4
    Rectangle {
        anchors.fill: parent
        radius: Math.min(7, height / 2)
        color: button.primary ? (area.pressed ? "#1660d0" : "#1a73e8") : (area.pressed ? "#555555" : "#404040")
        border.width: 0
        Rectangle {   // the light top edge
            anchors.fill: parent
            radius: parent.radius
            color: "transparent"
            border.color: Qt.rgba(1, 1, 1, 0.12)
        }
    }
    Text {
        id: label
        anchors.centerIn: parent
        text: button.text
        font.family: Theme.font
        font.pixelSize: button.fontSize
        color: "white"
    }
    MouseArea {
        id: area
        anchors.fill: parent
        enabled: button.usable
        onClicked: button.clicked()
    }
}
