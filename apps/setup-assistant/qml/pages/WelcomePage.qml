// SPDX-License-Identifier: GPL-3.0-or-later
// welcome: written by hand in glass over the wallpaper, then the desktop.
import QtQuick
import ".."

Item {
    id: page
    signal next
    signal back
    anchors.fill: parent

    // Written out by hand, on the same baseline as hello.
    Handwriting {
        id: welcomeWord
        word: "welcome"
        x: (page.width - width) / 2
        y: page.height * 0.5144 - baselineY
        written: shotPage !== "" ? 1 : 0
        NumberAnimation on written {
            from: 0; to: 1
            duration: welcomeWord.writingTime
            easing.type: Easing.Linear
            running: shotPage === ""
        }
    }
    Item {
        anchors.horizontalCenter: parent.horizontalCenter
        y: parent.height * 0.866 - height / 2
        width: Math.max(95, label.implicitWidth + 30)
        height: 35
        Rectangle {
            anchors.fill: parent
            radius: height / 2
            color: Qt.rgba(1, 1, 1, area.pressed ? 0.62 : 0.78)
            border.color: Qt.rgba(1, 1, 1, 0.9)
        }
        Text {
            id: label
            anchors.centerIn: parent
            text: qsTr("Get Started")
            font.family: Theme.font
            font.pixelSize: 13
            font.weight: Font.Medium
            color: "#1d1d1f"
        }
        MouseArea { id: area; anchors.fill: parent; onClicked: setup.start() }
    }
    Keys.onReturnPressed: setup.start()
    focus: true
}
