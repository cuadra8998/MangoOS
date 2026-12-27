// SPDX-License-Identifier: GPL-3.0-or-later
// Enable Location Services (GeoClue: the weather, the time zone, maps).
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
        icon: "location"
        iconSize: 83
        titleGap: 37
        title: qsTr("Enable Location Services")
        body: qsTr("Location Services allows apps like Weather and services like setting the time zone to gather and use data including your approximate location.")
        onBack: page.back()
        onNext: { win.choose("location", enable.checked); page.next(); }

        CheckBox {
            id: enable
            x: panel.column
            y: panel.contentTop + 23
            text: qsTr("Enable Location Services on this computer")
            fontSize: 14
            boxSize: 16
            checked: win.choices.location
        }
        Text {
            anchors.horizontalCenter: parent.horizontalCenter
            y: 523
            text: qsTr("About Location Services & Privacy…")
            font.family: Theme.font
            font.pixelSize: 14
            color: Theme.dark ? "#3b8cf5" : "#0a6ef5"
            TapHandler { onTapped: Qt.openUrlExternally("https://gitlab.freedesktop.org/geoclue/geoclue/-/wikis/home") }
        }
    }
    Keys.onReturnPressed: panel.next()
    focus: true
}
