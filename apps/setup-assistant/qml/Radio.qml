// SPDX-License-Identifier: GPL-3.0-or-later
// A macOS radio button with its label.
import QtQuick

Row {
    id: radio
    property bool checked: false
    property string text
    signal clicked
    spacing: 7
    Rectangle {
        anchors.verticalCenter: parent.verticalCenter
        // As macOS 26's checkboxes: a flat grey fill empty, blue with a
        // white dot chosen.
        width: 14; height: 14; radius: 7
        color: radio.checked ? Theme.control : (Theme.dark ? Qt.rgba(1, 1, 1, 0.1) : Qt.rgba(0, 0, 0, 0.09))
        Rectangle { visible: radio.checked; anchors.centerIn: parent; width: 5; height: 5; radius: 2.5; color: "white" }
    }
    Text {
        anchors.verticalCenter: parent.verticalCenter
        text: radio.text
        font.family: Theme.font
        font.pixelSize: 14
        color: Theme.text
    }
    TapHandler { onTapped: radio.clicked() }
}
