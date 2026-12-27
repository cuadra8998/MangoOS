// SPDX-License-Identifier: GPL-3.0-or-later
// Written and Spoken Languages: what the region usually uses, and a way to
// change each. (macOS's Dictation row is left out: MangoOS has none.)
import QtQuick
import ".."

Item {
    id: page
    signal next
    signal back
    anchors.fill: parent
    property bool customise: false

    Panel {
        id: panel
        anchors.centerIn: parent
        icon: "globe"
        iconSize: 83
        titleGap: 37
        title: page.customise ? qsTr("Input Sources") : qsTr("Written and Spoken Languages")
        body: page.customise ? qsTr("Choose the keyboard layout you type with.")
                             : qsTr("The following languages are commonly used in your region. You can set up your computer to use these settings or customise them individually.")
        secondaryText: page.customise ? "" : qsTr("Customise Settings")
        onSecondary: page.customise = true
        onBack: page.customise ? page.customise = false : page.back()
        onNext: {
            if (page.customise) {
                win.choose("keyboard", keyboards.model[keyboards.currentIndex]);
                page.customise = false;
            } else {
                page.next();
            }
        }

        Column {
            visible: !page.customise
            x: panel.column + 5
            y: panel.contentTop - 6
            spacing: 22
            Repeater {
                model: [
                    { icon: "globe-small", title: qsTr("Preferred Languages"), value: setup.languageName(win.choices.language) },
                    { icon: "keyboard", title: qsTr("Input Sources"), value: win.choices.keyboard.name }
                ]
                Row {
                    required property var modelData
                    spacing: 14
                    Image {
                        anchors.verticalCenter: parent.verticalCenter
                        width: 38; height: 38
                        fillMode: Image.PreserveAspectFit
                        source: "../icons/" + modelData.icon + ".svg"
                        sourceSize: Qt.size(52, 52)
                    }
                    Column {
                        anchors.verticalCenter: parent.verticalCenter
                        Text { text: modelData.title; font.family: Theme.font; font.pixelSize: 13; font.weight: Font.DemiBold; color: Theme.text }
                        Text { text: modelData.value; font.family: Theme.font; font.pixelSize: 13; color: Theme.body }
                    }
                }
            }
        }
        ListBox {
            id: keyboards
            visible: page.customise
            x: panel.column - 2
            y: panel.contentTop
            width: 464; height: 229
            rowHeight: 20.4
            fontSize: 13
            focusRing: true
            highlight: Theme.selection
            highlightText: "white"
            model: setup.keyboards.filter(k => k.variant === "")
            Component.onCompleted: {
                const i = model.findIndex(k => k.layout === win.choices.keyboard.layout);
                currentIndex = Math.max(0, i);
                positionAt(currentIndex);
            }
        }
    }
    Keys.onReturnPressed: panel.next()
    focus: true
}
