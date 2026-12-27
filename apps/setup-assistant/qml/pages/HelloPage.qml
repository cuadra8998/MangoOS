// SPDX-License-Identifier: GPL-3.0-or-later
// hello: written by hand in glass over the wallpaper, then hello in other
// languages fading in one after another, as macOS 26; and a pill to start.
import QtQuick
import ".."

Item {
    id: page
    signal next
    signal back
    anchors.fill: parent

    // Each greeting, with its language's "Continue".
    readonly property var greetings: [
        // In macOS's order as far as the video shows it: hello, hola, hallo.
        ["hello", "Get Started"], ["hola", "Continuar"], ["hallo", "Weiter"],
        ["bonjour", "Continuer"], ["ciao", "Continua"], ["hej", "Fortsätt"], ["salut", "Continuă"], ["ahoj", "Pokračovat"],
        ["merhaba", "Devam"], ["aloha", "Continue"]
    ]
    property int current: 0
    property bool front: true        // which of the two words is showing
    // The baseline, as macOS's hello (463 pt down on a 900 pt screen).
    readonly property real wordBaseline: height * 0.5144

    function advance() {
        current = (current + 1) % greetings.length;
        (front ? b : a).word = greetings[current][0];
        front = !front;
    }

    Handwriting {
        id: a
        word: "hello"
        x: (page.width - width) / 2
        y: page.wordBaseline - baselineY
        opacity: page.front ? 1 : 0
        Behavior on opacity { NumberAnimation { duration: 500; easing.type: Easing.InOutQuad } }
        // The first hello is written out, at macOS's steady pen speed.
        written: shotPage !== "" ? 1 : 0
        NumberAnimation on written {
            id: writing
            from: 0; to: 1
            duration: a.writingTime
            easing.type: Easing.Linear
            running: shotPage === ""
        }
    }
    Handwriting {
        id: b
        word: "hola"
        x: (page.width - width) / 2
        y: page.wordBaseline - baselineY
        opacity: page.front ? 0 : 1
        Behavior on opacity { NumberAnimation { duration: 500; easing.type: Easing.InOutQuad } }
    }
    Timer {
        // Each greeting stays about 3.6 s, as in the video.
        interval: 3600
        repeat: true
        running: !writing.running && shotPage === ""
        onTriggered: page.advance()
    }

    // The glass pill, in the greeting's language.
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
            text: page.greetings[page.current][1]
            font.family: Theme.font
            font.pixelSize: 13
            font.weight: Font.Medium
            color: "#1d1d1f"
        }
        MouseArea { id: area; anchors.fill: parent; onClicked: page.next() }
    }
    Keys.onReturnPressed: page.next()
    focus: true
}
