// SPDX-License-Identifier: GPL-3.0-or-later
// Language: macOS's Language Chooser, the symbol and title centred over a
// list of languages, each in itself, and an arrow to go on.
import QtQuick
import QtQuick.Effects
import ".."

Item {
    id: page
    signal next
    signal back
    anchors.fill: parent

    Panel {
        id: panel
        anchors.centerIn: parent
        canGoBack: false
        primaryText: ""
        Symbol {
            x: (parent.width - width) / 2
            y: 72
            width: 83; height: 83
            name: "globe"
        }
        Text {
            anchors.horizontalCenter: parent.horizontalCenter
            y: 179
            text: qsTr("Language")
            font.family: Theme.font
            font.pixelSize: 25
            font.weight: Font.Bold
            color: Theme.title
        }
        ListBox {
            id: list
            x: 274; y: 234
            width: 270; height: 286
            // The suggested language first, then the usual order (as macOS).
            readonly property var suggested: setup.languages.find(l => l.code === win.choices.language) || setup.languages[0]
            model: [suggested].concat(setup.languages.filter(l => l.code !== suggested.code))
            centered: true
            fontSize: 13
            textOffset: 2
        }
        // The arrow: Continue in no language.
        Item {
            x: 767; y: 563
            width: 36; height: 36
            Image {
                anchors.centerIn: parent
                width: 20; height: 20
                source: "../icons/arrow.svg"
                sourceSize: Qt.size(40, 40)
            }
            MouseArea { anchors.fill: parent; onClicked: page.pick() }
        }
    }
    function pick() {
        const code = list.model[list.currentIndex].code;
        win.choose("language", code);
        // What a language usually means: its region, keyboard and time zone.
        win.choose("region", setup.regionFor(code));
        win.choose("keyboard", setup.keyboardFor(code));
        win.choose("timeZone", setup.timeZoneFor(setup.regionFor(code)));
        page.next();
    }
    Keys.onReturnPressed: pick()
    focus: true

    Text {
        anchors.horizontalCenter: parent.horizontalCenter
        y: parent.height / 2 + 613 / 2 + 24
        width: 700
        horizontalAlignment: Text.AlignHCenter
        wrapMode: Text.Wrap
        text: qsTr("By using this software, you agree to the terms of the licences for the software. You can view them at https://github.com/cuadra8998/MangoOS")
        font.family: Theme.font
        font.pixelSize: 12
        font.weight: Font.DemiBold
        color: "white"
    }
}
