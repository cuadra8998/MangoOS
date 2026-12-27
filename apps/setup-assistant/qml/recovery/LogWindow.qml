// SPDX-License-Identifier: GPL-3.0-or-later
// Window > Recovery Log (⌘L), "Installer Log" while the installer is in
// front, as macOS names it: what Recovery and the installer did. As macOS's
// log window: a toolbar with the filter pop-up (Show Errors Only, Show
// Errors and Progress, Show All Logs; ⌘1-⌘3), a Search field and Save;
// the log under it, newest at the bottom. macOS also has Print: left out,
// as there's no printing in Recovery. The toolbar's capsules are Pantry's
// (MangoOS's toolbar), in dark; KWin gives the window MangoOS's title bar.
import QtQuick
import QtQuick.Window
import QtQuick.Dialogs
import org.kde.kirigami as Kirigami
import ".."

Window {
    id: logWindow
    property bool installer: false
    title: installer ? qsTr("Installer Log") : qsTr("Recovery Log")
    width: 760; height: 480
    minimumWidth: 480; minimumHeight: 260
    color: "#1e1e1f"

    // "errors", "progress" (errors and progress) or "all".
    // Opens on everything, so every step Recovery and the installer took is there.
    property string filter: "all"
    readonly property var filters: [
        { id: "errors", text: qsTr("Show Errors Only"), shortcut: "Ctrl+1" },
        { id: "progress", text: qsTr("Show Errors and Progress"), shortcut: "Ctrl+2" },
        { id: "all", text: qsTr("Show All Logs"), shortcut: "Ctrl+3" }
    ]
    readonly property var shown: recovery.log.filter(e =>
        (filter === "all" || e.level === "error" || (filter === "progress" && e.level === "progress"))
        && (search.text === "" || e.text.toLowerCase().indexOf(search.text.toLowerCase()) >= 0))
    function asText(entries) {
        return entries.map(e => e.time + "  " + e.text).join("\n") + "\n";
    }

    // Pantry's colours in dark (its Ink.qml).
    function wash(alpha) { return Qt.rgba(1, 1, 1, alpha); }
    component Capsule: Rectangle {
        height: 34
        radius: 17
        color: logWindow.wash(0.08)
        border.color: logWindow.wash(0.07)
    }

    // The toolbar.
    Item {
        id: toolbar
        x: 0; y: 0
        width: parent.width; height: 52
        Capsule {
            id: filterButton
            x: 10
            anchors.verticalCenter: parent.verticalCenter
            width: filterLabel.implicitWidth + 44
            Text {
                id: filterLabel
                x: 16
                anchors.verticalCenter: parent.verticalCenter
                text: logWindow.filters.find(f => f.id === logWindow.filter).text
                color: "white"
                font.family: Theme.font
                font.pixelSize: 13
            }
            Kirigami.Icon {
                anchors.right: parent.right; anchors.rightMargin: 12
                anchors.verticalCenter: parent.verticalCenter
                width: 10; height: 10
                source: "arrow-down-symbolic"
                isMask: true
                color: "white"
            }
            TapHandler {
                onTapped: recovery.popupMenu(logWindow.filters.map(f => ({ text: f.text, action: "filter:" + f.id, shortcut: f.shortcut })),
                                             filterButton, 0)
            }
        }
        Row {
            anchors.right: parent.right
            anchors.rightMargin: 10
            anchors.verticalCenter: parent.verticalCenter
            spacing: 10
            Capsule {
                width: saveLabel.implicitWidth + 32
                Text {
                    id: saveLabel
                    anchors.centerIn: parent
                    text: qsTr("Save")
                    color: "white"
                    font.family: Theme.font
                    font.pixelSize: 13
                }
                TapHandler { onTapped: saveDialog.open() }
            }
            Capsule {
                width: 200
                Kirigami.Icon {
                    x: 11
                    anchors.verticalCenter: parent.verticalCenter
                    width: 15; height: 15
                    source: "search-symbolic"
                    isMask: true
                    color: logWindow.wash(0.6)
                }
                TextInput {
                    id: search
                    x: 32
                    width: parent.width - 44
                    anchors.verticalCenter: parent.verticalCenter
                    color: "white"
                    font.family: Theme.font
                    font.pixelSize: 13
                    clip: true
                    selectByMouse: true
                    Text {
                        visible: !search.text && !search.activeFocus
                        text: qsTr("Search")
                        color: logWindow.wash(0.45)
                        font: search.font
                    }
                    Keys.onEscapePressed: { text = ""; focus = false; }
                }
            }
        }
    }
    Connections {
        target: recovery
        function onMenuTriggered(name) {
            if (name.startsWith("filter:")) logWindow.filter = name.slice(7);
        }
    }
    Shortcut { sequence: "Ctrl+1"; onActivated: logWindow.filter = "errors" }
    Shortcut { sequence: "Ctrl+2"; onActivated: logWindow.filter = "progress" }
    Shortcut { sequence: "Ctrl+3"; onActivated: logWindow.filter = "all" }
    Shortcut { sequence: "Ctrl+F"; onActivated: search.forceActiveFocus() }

    // The log.
    Rectangle {
        x: 0; y: toolbar.height
        width: parent.width; height: parent.height - y
        color: "#161617"
        Rectangle { width: parent.width; height: 1; color: logWindow.wash(0.08) }
        ListView {
            id: list
            anchors.fill: parent
            anchors.margins: 10
            clip: true
            model: logWindow.shown
            onCountChanged: positionViewAtEnd()
            delegate: Text {
                required property var modelData
                width: list.width
                wrapMode: Text.Wrap
                text: modelData.time + "  " + modelData.text
                color: modelData.level === "error" ? "#ff6961" : "#e6e6e6"
                font.family: "monospace"
                font.pixelSize: 11
                lineHeight: 1.15
            }
        }
        Text {
            visible: list.count === 0
            anchors.centerIn: parent
            text: logWindow.filter === "errors" ? qsTr("No errors") : qsTr("Nothing logged")
            color: logWindow.wash(0.45)
            font.family: Theme.font
            font.pixelSize: 13
        }
    }

    FileDialog {
        id: saveDialog
        title: qsTr("Save")
        fileMode: FileDialog.SaveFile
        defaultSuffix: "txt"
        nameFilters: [qsTr("Text (*.txt)")]
        // Everything is saved, whatever is shown (as macOS saves all messages).
        onAccepted: recovery.saveLog(selectedFile, logWindow.asText(recovery.log))
    }
}
