// SPDX-License-Identifier: GPL-3.0-or-later
// MangoOS Setup Assistant: the screens of macOS 26's first-start setup, in
// its order, on the blurred wallpaper. The Apple-only ones are left out or
// replaced (see the order below); every choice is applied at the end.
import QtQuick
import QtQuick.Window
import QtQuick.Effects

Window {
    id: win
    width: 1440
    height: 900
    visible: true
    visibility: windowed ? Window.Windowed : Window.FullScreen
    color: "black"
    title: qsTr("Setup Assistant")

    // macOS's order. Left out: Transfer Your Data (no Migration Assistant),
    // Siri, Screen Time and FileVault (disk encryption is the installer's).
    // Replaced: Apple Account (Online Accounts), Analytics (KDE's feedback),
    // Terms and Conditions (MangoOS's licences). Appearance is under
    // Accessibility's Cognitive, as on macOS 26.
    readonly property var order: [
        "Hello", "Language", "Region", "Languages", "Accessibility", "Privacy",
        "Account", "OnlineAccounts", "Terms", "Location", "TimeZone",
        "Feedback", "Updates", "Welcome"
    ]
    property int index: 0
    property int direction: 1

    // Every choice, filled in by the screens and applied when setup ends.
    property var choices: ({
        language: "en_US", region: "US",
        keyboard: { layout: "us", variant: "", name: "English (US)" },
        timeZone: "America/Los_Angeles", automaticTimeZone: false,
        fullName: "", accountName: "", password: "", hint: "", avatar: "",
        appearance: "light", accessibility: {}, location: false,
        feedback: false, autoUpdate: true, onlineAccounts: []
    })
    function choose(key, value) {
        const next = Object.assign({}, choices);
        next[key] = value;
        choices = next;
    }

    property string previous: ""
    // How long a screen's symbol waits before drawing on: after the reveal.
    readonly property int symbolDelay: previous === "Hello" ? 470 : 0
    function go(step) {
        previous = order[index];
        direction = step;
        index = Math.max(0, Math.min(order.length - 1, index + step));
    }
    function goTo(name) {
        const i = order.indexOf(name);
        if (i >= 0) { previous = order[index]; direction = i > index ? 1 : -1; index = i; }
    }

    Component.onCompleted: {
        Theme.dark = startDark;
        // --shot Page/state...: open a screen in a given state (for overlays).
        if (shotPage !== "") goTo(shotPage.split("/")[0]);
    }

    // What the glass words (hello, welcome) refract.
    readonly property Item backdrop: wallpaperBlur

    // The wallpaper: sharp behind hello and welcome, blurred behind the panels.
    Image {
        id: wallpaper
        anchors.fill: parent
        source: setup.wallpaper
        fillMode: Image.PreserveAspectCrop
        sourceSize.width: 1920
        visible: false
    }
    MultiEffect {
        id: wallpaperBlur
        anchors.fill: parent
        source: wallpaper
        blurEnabled: true
        blurMax: 64
        blur: (order[index] === "Hello" || order[index] === "Welcome") ? 0 : 1
        // Blurring is quick (leaving hello); clearing is slow (arriving at welcome).
        Behavior on blur { NumberAnimation { duration: wallpaperBlur.blur < 0.5 ? 150 : 600; easing.type: Easing.OutCubic } }
        saturation: 0.1
    }

    // The menu bar's logo, and nothing else on the left.
    Image {
        x: 17; y: 4
        width: 16; height: 16
        visible: order[index] !== "Hello" && order[index] !== "Welcome"
        source: "icons/mango-white.svg"
        sourceSize: Qt.size(32, 32)
    }
    MenuBar {
        anchors.top: parent.top
        anchors.right: parent.right
        visible: order[index] !== "Hello" && order[index] !== "Welcome"
        keyboardName: choices.keyboard.name
    }

    // The current screen, sliding in from the side it's going to.
    Loader {
        id: screen
        width: parent.width
        height: parent.height
        source: "pages/" + order[index] + "Page.qml"
        onStatusChanged: if (status === Loader.Error) console.warn("Setup Assistant: can't load", source)
        onLoaded: {
            const parts = shotPage.split("/");
            if (parts.length > 1 && parts[0] === order[index] && item.shot) item.shot(parts.slice(1));
            // As macOS: from hello the wallpaper blurs, then the panel fades
            // in and its symbol draws on; between panels the content just
            // changes; welcome fades in over the clearing wallpaper.
            reveal.stop(); fadeIn.stop();
            if (shotPage !== "") screen.opacity = 1;
            else if (win.previous === "Hello") reveal.restart();
            else if (order[index] === "Welcome" || order[index] === "Hello") fadeIn.restart();
            else screen.opacity = 1;
        }
        SequentialAnimation {
            id: reveal
            PropertyAction { target: screen; property: "opacity"; value: 0 }
            PauseAnimation { duration: 250 }
            NumberAnimation { target: screen; property: "opacity"; to: 1; duration: 200; easing.type: Easing.OutQuad }
        }
        NumberAnimation { id: fadeIn; target: screen; property: "opacity"; from: 0; to: 1; duration: 400 }
    }
    Connections {
        target: screen.item
        ignoreUnknownSignals: true
        function onNext() { win.go(1) }
        function onBack() { win.go(-1) }
    }

    // Text under the panel (macOS: the VoiceOver and accessibility hints).
    Text {
        visible: ["Hello", "Welcome", "Language"].indexOf(order[index]) < 0
        anchors.horizontalCenter: parent.horizontalCenter
        y: parent.height / 2 + 613 / 2 + 24
        horizontalAlignment: Text.AlignHCenter
        text: qsTr("Press Alt-Super-F5 to view accessibility options.")
        font.family: Theme.font
        font.pixelSize: 12
        font.weight: Font.DemiBold
        color: "white"
        style: Text.Raised
        styleColor: Qt.rgba(0, 0, 0, 0.15)
    }
}
