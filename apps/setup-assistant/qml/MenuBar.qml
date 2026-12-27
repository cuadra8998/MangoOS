// SPDX-License-Identifier: GPL-3.0-or-later
// Setup's menu bar, at the top right: the keyboard layout, cellular bars
// (with a modem), the battery (the menu bar's own: MangoCellular.qml,
// MangoBattery.qml) and the clock.
import QtQuick

Row {
    id: bar
    property string keyboardName
    height: 24
    rightPadding: 14
    spacing: 16
    Row {
        anchors.verticalCenter: parent.verticalCenter
        spacing: 6
        Text {
            anchors.verticalCenter: parent.verticalCenter
            // macOS names the common layouts this way.
            text: ({ "English (UK)": "British", "English (US)": "U.S." })[bar.keyboardName] || bar.keyboardName
            font.family: Theme.font
            font.pixelSize: 13
            font.weight: Font.Medium
            color: "white"
        }
        Image {
            anchors.verticalCenter: parent.verticalCenter
            width: 16; height: 12
            source: "icons/keyboard-white.svg"
            sourceSize: Qt.size(32, 24)
        }
    }
    // In Loaders: without the network or battery module, only that goes missing.
    Loader {
        anchors.verticalCenter: parent.verticalCenter
        visible: !!item && item.present
        source: "MangoCellular.qml"
    }
    Loader {
        anchors.verticalCenter: parent.verticalCenter
        visible: !!item && item.present
        source: "MangoBattery.qml"
    }
    Text {
        id: clock
        anchors.verticalCenter: parent.verticalCenter
        // As the menu bar: "Sat 28 Mar  10:49", in the chosen language's style.
        function now() { return Qt.formatDate(new Date(), "ddd d MMM") + "  " + setup.clock(); }
        text: now()
        font.family: Theme.font
        font.pixelSize: 13
        font.weight: Font.Medium
        color: "white"
        Timer { interval: 10000; running: true; repeat: true; onTriggered: clock.text = clock.now() }
    }
}
