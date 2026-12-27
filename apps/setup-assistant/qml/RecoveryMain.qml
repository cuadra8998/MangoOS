// SPDX-License-Identifier: GPL-3.0-or-later
// MangoOS Recovery, on the Recovery USB stick: as macOS Recovery it starts
// with the Language chooser (Setup's own screen), then the window of
// options: Restore a Previous Version (where macOS has Time Machine),
// Install MangoOS, Firefox and Disk Utility. Terminal is in the Utilities
// menu, as on macOS. Always dark, on the dark Recovery background.
import QtQuick
import QtQuick.Window
import QtQuick.Shapes
import "recovery"

Window {
    id: win
    width: 1440
    height: 900
    visible: true
    visibility: windowed ? Window.Windowed : Window.FullScreen
    color: "black"
    title: qsTr("Recovery")

    // "Language", "Options", "Install" or "Restore".
    property string page: "Language"
    // What Setup's Language screen fills in (only the language is used here).
    property var choices: ({ language: "en_US", region: "US",
                             keyboard: { layout: "us", variant: "", name: "English (US)" },
                             timeZone: "UTC" })
    function choose(key, value) {
        const next = Object.assign({}, choices);
        next[key] = value;
        choices = next;
    }
    readonly property int symbolDelay: 0
    // The app named in the menu bar, as macOS (its frontmost app).
    readonly property string appName: page === "Install" ? qsTr("Install MangoOS")
                                    : page === "Restore" ? qsTr("Restore") : qsTr("Recovery")

    // Where macOS places a window: centred across, a quarter of the way down
    // the space under the menu bar (measured: 0.255 of it).
    function windowTop(h) { return 24 + Math.max(0, (height - 24 - h) * 0.255); }

    Component.onCompleted: {
        Theme.dark = true;
        // --shot Page/state...: open a screen in a given state (for overlays).
        if (shotPage !== "") page = shotPage.split("#")[0].split("/")[0];
        // --test PAGE#about / #log / #menu:N / #wifi / #battery / #wifipassword /
        // #wifienterprise: open it (for checks).
        if (shotPage.indexOf("#") >= 0) shotAction.start();
        recovery.loadDisks();
    }

    Timer {
        id: shotAction
        interval: queue.length > 1 ? 500 : 900
        // Several, one after another: "#wifi+battery".
        property var queue: (shotPage.split("#")[1] || "").split("+")
        repeat: true
        onTriggered: {
            const what = queue.shift();
            if (!queue.length) stop();
            if (what === "about") showAbout();
            else if (what === "log") menuBar.action("log");
            else if (what.startsWith("menu:")) menuBar.show(parseInt(what.slice(5)));
            else if (what === "wifipassword") network.simulate("Home Network", "wpa", false);
            else if (what === "wifienterprise") network.simulate("Office", "enterprise", true);
            else menuBar.openExtra(what);
        }
    }

    // The Recovery background: a dark grey, lightest in the middle.
    Shape {
        anchors.fill: parent
        ShapePath {
            strokeWidth: -1
            fillGradient: RadialGradient {
                centerX: win.width / 2; centerY: win.height * 0.42
                focalX: centerX; focalY: centerY
                centerRadius: Math.hypot(win.width, win.height) * 0.6
                GradientStop { position: 0; color: "#0b0b0b" }
                GradientStop { position: 0.55; color: "#080808" }
                GradientStop { position: 1; color: "#020202" }
            }
            PathRectangle { width: win.width; height: win.height }
        }
    }

    RecoveryMenuBar {
        id: menuBar
        width: parent.width
        appName: win.appName
        language: win.choices.language
        installer: win.page === "Install"
        onAction: name => {
            if (name === "restart") recovery.restart();
            else if (name === "shutdown") recovery.shutDown();
            else if (name === "about") win.showAbout();
            else if (name === "quit") { if (!recovery.installing && win.page !== "Language") win.page = "Options"; }
            else if (name === "log") { logWindow.show(); logWindow.raise(); logWindow.requestActivate(); }
            else if (name === "terminal") recovery.launch("terminal", win.choices.language);
        }
    }

    // Window > Recovery Log / Installer Log.
    LogWindow {
        id: logWindow
        transientParent: win
        installer: win.page === "Install"
    }

    // About Recovery / About Install MangoOS: MangoOS's About window for
    // apps (the global menu's ApplicationAboutWindow), as any app's.
    property var aboutWindow: null
    function showAbout() {
        if (!aboutWindow) {
            const c = Qt.createComponent("file:///usr/lib64/qt6/qml/plasma/applet/org/kde/mac/tahoe/liquid/globalmenu/ApplicationAboutWindow.qml");
            if (c.status !== Component.Ready) { console.warn("Recovery: About window:", c.errorString()); return; }
            aboutWindow = c.createObject(win, { transientParent: win });
        }
        aboutWindow.applicationInfo = {
            name: win.appName,
            description: win.page === "Install" ? qsTr("Installs MangoOS on this computer.")
                                                : qsTr("Reinstall MangoOS, get help online and repair disks."),
            icon: Qt.resolvedUrl("icons/mangoos-badge.svg"),
            applicationId: "org.mangoos.Recovery",
            desktopFile: "",
            executable: "/usr/libexec/mangoos-setup-assistant"
        };
        aboutWindow.show();
        aboutWindow.raise();
        aboutWindow.requestActivate();
    }

    Loader {
        id: screen
        anchors.fill: parent
        anchors.topMargin: 0
        source: win.page === "Language" ? "pages/LanguagePage.qml" : "recovery/" + win.page + "Page.qml"
        onStatusChanged: if (status === Loader.Error) console.warn("Recovery: can't load", source)
        onLoaded: {
            const parts = shotPage.split("/");
            if (parts.length > 1 && parts[0] === win.page && item.shot) item.shot(parts.slice(1));
        }
    }
    Connections {
        target: screen.item
        ignoreUnknownSignals: true
        function onNext() { if (win.page === "Language") win.page = "Options"; }
        function onBack() { win.page = "Options"; }
        function onOpen(what) {
            if (what === "install") win.page = "Install";
            else if (what === "restore") win.page = "Restore";
            else recovery.launch(what, win.choices.language);
        }
    }

    // A Wi-Fi network that needs a password asks here (src/networkagent.cpp).
    WifiPasswordAlert {
        z: 100
        backdrop: screen
    }
}
