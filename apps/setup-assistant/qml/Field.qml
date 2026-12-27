// SPDX-License-Identifier: GPL-3.0-or-later
// A macOS text field: 26 pt tall, a faint edge, a blue ring while typing.
import QtQuick
import QtQuick.Controls.Basic

TextField {
    id: field
    property bool invalid: false
    implicitHeight: 26
    leftPadding: 6
    rightPadding: 6
    topPadding: 0
    bottomPadding: 0
    verticalAlignment: TextInput.AlignVCenter
    font.family: Theme.font
    font.pixelSize: 14
    color: Theme.text
    placeholderTextColor: Theme.dark ? "#8a8a8a" : "#a3a3a3"
    selectionColor: "#b3d7ff"
    selectedTextColor: Theme.text
    passwordCharacter: "●"
    background: Item {
        Rectangle {
            anchors.fill: parent
            anchors.margins: field.activeFocus ? -3 : 0
            radius: field.activeFocus ? 8 : 5
            color: "transparent"
            border.color: field.invalid ? "#e0443e" : (Theme.dark ? "#3d7fc0" : "#7aa7e6")
            border.width: 3
            visible: field.activeFocus || field.invalid
        }
        Rectangle {
            anchors.fill: parent
            radius: 5
            color: Theme.dark ? "#232323" : "#ffffff"
            border.color: Theme.dark ? Qt.rgba(1, 1, 1, 0.07) : Qt.rgba(0, 0, 0, 0.1)
        }
    }
}
