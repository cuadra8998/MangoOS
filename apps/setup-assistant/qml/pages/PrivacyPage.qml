// SPDX-License-Identifier: GPL-3.0-or-later
// Data & Privacy, in MangoOS's words.
import QtQuick
import ".."

Item {
    id: page
    signal next
    signal back
    anchors.fill: parent

    Panel {
        id: panel
        anchors.centerIn: parent
        icon: "privacy"
        iconSize: 90
        titleGap: 18
        title: qsTr("Data & Privacy")
        body: qsTr("MangoOS doesn't collect your personal information. Your files, accounts and settings stay on this computer unless you choose to share them.")
              + "<br><br>" + qsTr("Some features, such as software updates and the weather, connect to the internet to work. They send only what they need.")
              + "<br><br>" + qsTr("MangoOS is built on Fedora and KDE, which believe privacy is a fundamental right. All of it is open source, so anyone can check how it handles your data.")
        onBack: page.back()
        onNext: page.next()

        Row {
            x: panel.column
            y: panel.contentTop - 13
            spacing: 6
            Rectangle {
                anchors.verticalCenter: parent.verticalCenter
                width: 13; height: 13; radius: 6.5
                color: Theme.dark ? "#3b8cf5" : "#0a6ef5"
                Text { anchors.centerIn: parent; text: "i"; font.family: Theme.font; font.pixelSize: 10; font.bold: true; color: Theme.dark ? "#1a1a1a" : "white" }
            }
            Text {
                anchors.verticalCenter: parent.verticalCenter
                text: qsTr("Learn More…")
                font.family: Theme.font
                font.pixelSize: 14
                color: Theme.dark ? "#3b8cf5" : "#0a6ef5"
                TapHandler { onTapped: Qt.openUrlExternally("https://github.com/cuadra8998/MangoOS#privacy") }
            }
        }
    }
    Keys.onReturnPressed: panel.next()
    focus: true
}
