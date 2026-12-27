// SPDX-License-Identifier: GPL-3.0-or-later
// Recovery's menu bar, as macOS Recovery's: the logo, the app's name in
// bold and its menus on the left; Wi-Fi and the battery on the right,
// drawn by Tahoe Liquid KDE's own menu bar pieces. The menus are real menus
// (Recovery::popupMenu), so MangoOS's style and KWin's glass draw them as
// every app's; a title open shows Tahoe's capsule behind it.
// What's in them follows macOS Recovery's menus (Apple's "Use macOS
// Recovery" guide): Window > Recovery Log (⌘L), named Installer Log while
// the installer is in front, as macOS's installer names it.
import QtQuick
import ".."

Rectangle {
    id: bar
    property string appName
    property string language
    property bool installer: false
    signal action(string name)
    height: 24
    color: "#0e0e0e"

    readonly property var menus: [
        { title: "", items: [
            { text: qsTr("Restart"), action: "restart" },
            { text: qsTr("Shut Down"), action: "shutdown" } ] },
        { title: bar.appName, bold: true, items: [
            { text: qsTr("About %1").arg(bar.appName), action: "about" },
            { separator: true },
            { text: qsTr("Quit %1").arg(bar.appName), action: "quit", shortcut: "Ctrl+Q", enabled: bar.installer } ] },
        { title: qsTr("File"), items: [
            { text: qsTr("Close Window"), action: "close", shortcut: "Ctrl+W", enabled: false } ] },
        { title: qsTr("Edit"), items: [
            { text: qsTr("Undo"), shortcut: "Ctrl+Z", enabled: false },
            { text: qsTr("Redo"), shortcut: "Ctrl+Shift+Z", enabled: false },
            { separator: true },
            { text: qsTr("Cut"), shortcut: "Ctrl+X", enabled: false },
            { text: qsTr("Copy"), shortcut: "Ctrl+C", enabled: false },
            { text: qsTr("Paste"), shortcut: "Ctrl+V", enabled: false },
            { text: qsTr("Select All"), shortcut: "Ctrl+A", enabled: false } ] },
        { title: qsTr("Utilities"), items: [
            { text: qsTr("Terminal"), action: "terminal" } ] },
        { title: qsTr("Window"), items: [
            { text: qsTr("Minimise"), shortcut: "Ctrl+M", enabled: false },
            { text: qsTr("Zoom"), enabled: false },
            { separator: true },
            { text: bar.installer ? qsTr("Installer Log") : qsTr("Recovery Log"), action: "log", shortcut: "Ctrl+L" } ] }
    ]
    property int open: -1

    Connections {
        target: recovery
        function onMenuTriggered(name) { bar.open = -1; bar.action(name); }
        function onMenuClosed() { bar.open = -1; }
    }
    function show(i) {
        extras.closeAll();   // the Wi-Fi or Battery menu, if open
        bar.open = i;
        const t = titles.itemAt(i);
        recovery.popupMenu(bar.menus[i].items, t, i === 0 ? -6 : -10);
    }

    Row {
        x: 19
        height: parent.height
        spacing: 0
        Repeater {
            id: titles
            model: bar.menus
            Item {
                id: title
                required property var modelData
                required property int index
                width: index === 0 ? 38 : label.implicitWidth + 21
                height: bar.height
                // Tahoe's capsule (PanelCapsule) behind the open title.
                Rectangle {
                    anchors.verticalCenter: parent.verticalCenter
                    x: title.index === 0 ? -6 : -10
                    width: parent.width - (title.index === 0 ? 10 : 1)
                    height: 22
                    radius: height / 2
                    color: "white"
                    opacity: 0.18
                    visible: bar.open === title.index
                }
                Image {
                    visible: title.index === 0
                    anchors.verticalCenter: parent.verticalCenter
                    width: 16; height: 16
                    source: "../icons/mango-white.svg"
                    sourceSize: Qt.size(32, 32)
                }
                Text {
                    id: label
                    visible: title.index > 0
                    anchors.verticalCenter: parent.verticalCenter
                    text: title.modelData.title
                    font.family: Theme.font
                    font.pixelSize: 13
                    font.weight: title.modelData.bold ? Font.Bold : Font.Medium
                    color: "white"
                }
                MouseArea {
                    anchors.fill: parent
                    onClicked: bar.show(title.index)
                }
            }
        }
    }

    // Wi-Fi and the battery: Tahoe Liquid KDE's own, with their menus.
    function openExtra(name) { extras.open(name); }
    TahoeMenuExtras {
        id: extras
        anchors.right: parent.right
        anchors.rightMargin: 7
        anchors.verticalCenter: parent.verticalCenter
    }

    // The shortcuts work without opening the menus.
    Shortcut { sequence: "Ctrl+L"; onActivated: bar.action("log") }
    Shortcut { sequence: "Ctrl+Q"; enabled: bar.installer; onActivated: bar.action("quit") }
}
