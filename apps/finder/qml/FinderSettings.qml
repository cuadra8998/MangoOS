// SPDX-License-Identifier: GPL-3.0-or-later
// Finder Settings (Ctrl+,): General, Tags, Sidebar and Advanced, as on macOS,
// and LocalDrop's (LocalSend's settings, as LocalDrop is Pantry's own).
// Every switch applies at once; the values live in mangoosrc [Finder].
import QtQuick
import QtQuick.Controls as QQC2
import QtQuick.Dialogs
import QtQuick.Layouts
import QtQuick.Window
import org.kde.kirigami as Kirigami
import org.kde.mac.tahoe.launcher as Native

Window {
    id: settings
    flags: Qt.Window | Qt.FramelessWindowHint
    color: "transparent"
    width: 430
    height: 86 + pages.currentItem.implicitHeight + 24
    title: qsTr("Pantry Settings")
    property int tab: 0

    function value(key, fallback) { return host.setting(key, fallback); }
    function set(key, v) { host.setSetting(key, v); }

    Native.ControlGlass {
        window: settings
        maskWindow: false
        surfaces: [{ x: 0, y: 0, width: settings.width, height: settings.height, radius: 18 }]
    }
    Rectangle {
        anchors.fill: parent
        radius: 18
        color: Ink.tint(0.86)
        border.color: Ink.wash(0.12)
    }

    // Title and the four tab buttons.
    Item {
        id: top
        width: parent.width
        height: 86
        DragHandler { target: null; onActiveChanged: if (active) settings.startSystemMove() }
        Rectangle {
            x: 16; y: 14
            width: 13; height: 13; radius: 6.5
            color: "#ff5f57"
            TapHandler { onTapped: settings.close() }
        }
        Text {
            anchors.horizontalCenter: parent.horizontalCenter
            y: 10
            text: [qsTr("General"), qsTr("Tags"), qsTr("Sidebar"), qsTr("Advanced"), qsTr("LocalDrop")][settings.tab]
            color: Ink.text
            font.pixelSize: 13
            font.weight: Font.DemiBold
        }
        Row {
            anchors.horizontalCenter: parent.horizontalCenter
            y: 32
            spacing: 6
            Repeater {
                model: [
                    { name: qsTr("General"), icon: "configure-symbolic" },
                    { name: qsTr("Tags"), icon: "tag-symbolic" },
                    { name: qsTr("Sidebar"), icon: "sidebar-show-symbolic" },
                    { name: qsTr("Advanced"), icon: "preferences-other-symbolic" },
                    { name: qsTr("LocalDrop"), icon: "qrc:/qml/icons/localdrop.svg" },
                ]
                delegate: Rectangle {
                    required property var modelData
                    required property int index
                    width: 72; height: 48
                    radius: 10
                    color: settings.tab === index ? Ink.wash(0.14) : (tabHover.hovered ? Ink.wash(0.06) : "transparent")
                    Kirigami.Icon {
                        anchors.horizontalCenter: parent.horizontalCenter
                        y: 6
                        width: 20; height: 20
                        source: parent.modelData.icon
                        isMask: true
                        color: settings.tab === parent.index ? Kirigami.Theme.highlightColor : Ink.text
                    }
                    Text {
                        anchors.horizontalCenter: parent.horizontalCenter
                        y: 29
                        text: parent.modelData.name
                        color: Ink.text
                        font.pixelSize: 11
                    }
                    HoverHandler { id: tabHover }
                    TapHandler { onTapped: settings.tab = parent.index }
                }
            }
        }
        Rectangle { anchors.bottom: parent.bottom; width: parent.width; height: 1; color: Ink.wash(0.08) }
    }

    component Heading: Text { color: Ink.text; font.pixelSize: 13; topPadding: 6 }
    component Check: QQC2.CheckBox {
        property string key
        property bool fallback: true
        checked: settings.value(key, fallback)
        onToggled: settings.set(key, checked)
        palette.windowText: Ink.text
    }

    StackLayout {
        id: pages
        anchors.top: top.bottom
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.margins: 20
        currentIndex: settings.tab
        readonly property Item currentItem: children[currentIndex]

        // ---- General ---------------------------------------------------------
        ColumnLayout {
            spacing: 2
            Heading { text: qsTr("Show these items on the desktop:") }
            Check { key: "Desktop_harddisks"; fallback: true; text: qsTr("Hard disks") }
            Check { key: "Desktop_external"; text: qsTr("External disks") }
            Check { key: "Desktop_cds"; text: qsTr("CDs, DVDs, and iPods") }
            Check { key: "Desktop_servers"; fallback: false; text: qsTr("Connected servers") }
            Heading { text: qsTr("New Pantry windows show:"); topPadding: 14 }
            QQC2.ComboBox {
                readonly property var keys: ["home", "desktop", "documents", "downloads", "recents"]
                model: [qsTr("Home"), qsTr("Desktop"), qsTr("Documents"), qsTr("Downloads"), qsTr("Recents")]
                currentIndex: Math.max(0, keys.indexOf(String(settings.value("NewWindowTarget", "home"))))
                onActivated: settings.set("NewWindowTarget", keys[currentIndex])
            }
            Item { implicitHeight: 8 }
            Check { key: "OpenFoldersInTabs"; text: qsTr("Open folders in tabs instead of new windows") }
        }

        // ---- Tags --------------------------------------------------------------
        ColumnLayout {
            spacing: 2
            Heading { text: qsTr("Show these tags in the sidebar:") }
            Repeater {
                model: ["Red", "Orange", "Yellow", "Green", "Blue", "Purple", "Gray"]
                delegate: RowLayout {
                    required property string modelData
                    spacing: 8
                    Check { key: "TagShown_" + parent.modelData; text: "" }
                    TagDots { tags: [parent.modelData]; size: 12 }
                    Text { text: qsTr(parent.modelData); color: Ink.text; font.pixelSize: 13 }
                }
            }
        }

        // ---- Sidebar ------------------------------------------------------------
        ColumnLayout {
            spacing: 2
            Heading { text: qsTr("Favorites") }
            Check { key: "Sidebar_localdrop"; text: qsTr("LocalDrop") }
            Check { key: "Sidebar_recents"; text: qsTr("Recents") }
            Check { key: "Sidebar_desktop"; text: qsTr("Desktop") }
            Check { key: "Sidebar_documents"; text: qsTr("Documents") }
            Check { key: "Sidebar_downloads"; text: qsTr("Downloads") }
            Check { key: "Sidebar_movies"; text: qsTr("Movies") }
            Check { key: "Sidebar_music"; text: qsTr("Music") }
            Check { key: "Sidebar_pictures"; text: qsTr("Pictures") }
            Check { key: "Sidebar_home"; text: qsTr("Home") }
            Heading { text: qsTr("Locations"); topPadding: 10 }
            Check { key: "Sidebar_harddisks"; fallback: false; text: qsTr("Hard disks") }
            Check { key: "Sidebar_external"; text: qsTr("External disks") }
            Check { key: "Sidebar_cds"; text: qsTr("CDs, DVDs, and iOS Devices") }
            Check { key: "Sidebar_network"; text: qsTr("Network") }
            Heading { text: qsTr("Tags"); topPadding: 10 }
            Check { key: "Sidebar_tags"; text: qsTr("Recent Tags") }
        }

        // ---- Advanced -------------------------------------------------------------
        ColumnLayout {
            spacing: 2
            Check { key: "ShowExtensions"; fallback: false; text: qsTr("Show all filename extensions") }
            Check { key: "WarnExtension"; text: qsTr("Show warning before changing an extension") }
            Check { key: "WarnEmptyTrash"; text: qsTr("Show warning before emptying the Trash") }
            QQC2.CheckBox {
                text: qsTr("Remove items from the Trash after 30 days")
                checked: host.trashLifetime() === 30
                onToggled: host.setTrashLifetime(checked ? 30 : 0)
            }
            Heading { text: qsTr("Keep folders on top:"); topPadding: 10 }
            Check { key: "FoldersFirst"; fallback: false; text: qsTr("In windows when sorting by name") }
            Check {
                key: "DesktopFoldersFirst"
                text: qsTr("On Desktop")
                onToggled: host.setDesktopFoldersFirst(checked)
            }
        }

        // ---- LocalDrop ---------------------------------------------------------------
        ColumnLayout {
            spacing: 4
            Heading { text: qsTr("Name others see:") }
            QQC2.TextField {
                Layout.fillWidth: true
                text: localDrop.name
                onEditingFinished: localDrop.setName(text)
            }
            Heading { text: qsTr("Save received items to:"); topPadding: 10 }
            RowLayout {
                Layout.fillWidth: true
                Text {
                    Layout.fillWidth: true
                    text: decodeURIComponent(String(localDrop.destination).replace("file://", "")).replace(/^\/var\/home\/[^/]+|^\/home\/[^/]+/, "~")
                    elide: Text.ElideMiddle
                    color: Ink.text
                    font.pixelSize: 13
                }
                QQC2.Button { text: qsTr("Choose…"); onClicked: destinationPicker.open() }
            }
            FolderDialog {
                id: destinationPicker
                currentFolder: localDrop.destination
                onAccepted: localDrop.setDestination(selectedFolder)
            }
            Heading { text: qsTr("Accept without asking from:"); topPadding: 10 }
            QQC2.ComboBox {
                readonly property var keys: ["off", "favorites", "everyone"]
                model: [qsTr("No One (always ask)"), qsTr("Favorites"), qsTr("Everyone")]
                currentIndex: Math.max(0, keys.indexOf(localDrop.quickSave))
                onActivated: localDrop.setQuickSave(keys[currentIndex])
            }
            QQC2.CheckBox {
                id: pinCheck
                Layout.topMargin: 6
                text: qsTr("Require a PIN to send to this computer")
                checked: localDrop.requirePin
                onToggled: if (!checked) localDrop.setRequirePin(false, "")
                           else if (pinField.text.length) localDrop.setRequirePin(true, pinField.text)
                palette.windowText: Ink.text
            }
            QQC2.TextField {
                id: pinField
                visible: pinCheck.checked
                Layout.leftMargin: 26
                placeholderText: qsTr("PIN")
                text: localDrop.pin
                onEditingFinished: if (pinCheck.checked) localDrop.setRequirePin(text.length > 0, text)
            }
            QQC2.CheckBox {
                text: qsTr("Keep a history of received items")
                checked: localDrop.saveHistory
                onToggled: localDrop.setSaveHistory(checked)
                palette.windowText: Ink.text
            }

            Heading { text: qsTr("Favorites"); topPadding: 10; visible: localDrop.favorites.length > 0 }
            Repeater {
                model: localDrop.favorites
                delegate: RowLayout {
                    required property var modelData
                    Layout.fillWidth: true
                    Text { text: "★"; color: "#ff9f0a"; font.pixelSize: 12 }
                    Text { Layout.fillWidth: true; text: parent.modelData.alias + "  ·  " + parent.modelData.ip; color: Ink.text; font.pixelSize: 12; elide: Text.ElideRight }
                    QQC2.ToolButton { text: qsTr("Remove"); onClicked: localDrop.removeFavorite(parent.modelData.fingerprint) }
                }
            }

            RowLayout {
                Layout.fillWidth: true
                Layout.topMargin: 10
                Heading { Layout.fillWidth: true; text: qsTr("Received"); topPadding: 0 }
                QQC2.ToolButton { visible: localDrop.history.length > 0; text: qsTr("Clear"); onClicked: localDrop.clearHistory() }
            }
            Text { visible: localDrop.history.length === 0; text: qsTr("Nothing yet."); color: Ink.wash(0.5); font.pixelSize: 12 }
            Repeater {
                model: localDrop.history.slice(0, 6)
                delegate: Rectangle {
                    required property var modelData
                    required property int index
                    Layout.fillWidth: true
                    implicitHeight: 34
                    radius: 6
                    color: rowHover.hovered ? Ink.wash(0.06) : "transparent"
                    Column {
                        x: 6; anchors.verticalCenter: parent.verticalCenter
                        width: parent.width - 12
                        Text { width: parent.width; text: parent.parent.modelData.name; color: Ink.text; font.pixelSize: 12; elide: Text.ElideMiddle; maximumLineCount: 1 }
                        Text {
                            text: qsTr("From %1 · %2").arg(parent.parent.modelData.from).arg(new Date(parent.parent.modelData.time).toLocaleString(Qt.locale(), Locale.ShortFormat))
                            color: Ink.wash(0.5); font.pixelSize: 10
                        }
                    }
                    HoverHandler { id: rowHover; cursorShape: parent.modelData.path ? Qt.PointingHandCursor : Qt.ArrowCursor }
                    TapHandler {
                        onTapped: parent.modelData.path ? host.open("file://" + parent.modelData.path) : localDrop.copyText(parent.modelData.name)
                    }
                }
            }
            Text {
                Layout.topMargin: 10
                Layout.fillWidth: true
                wrapMode: Text.Wrap
                color: Ink.wash(0.45)
                font.pixelSize: 10
                text: qsTr("LocalDrop works with LocalSend on phones and computers. It uses LocalSend's port (53317) and encryption, so they always find each other.")
            }
        }
    }
}
