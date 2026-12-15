// SPDX-License-Identifier: GPL-3.0-or-later
// Finder's toolbar: back/forward, the folder's name, then the view switcher,
// Group, Share, Tags, Action and Search - each a glass capsule.
import QtQuick
import QtQuick.Controls as QQC2
import org.kde.kirigami as Kirigami

Item {
    id: toolbar
    property string title
    // A small mark before the title (LocalDrop's, as AirDrop's window has).
    property string titleIcon
    property bool canBack
    property bool canForward
    property string viewMode
    property alias searchText: search.text
    signal back()
    signal forward()
    signal viewChosen(string mode)
    signal actionMenu(point at)
    signal groupMenu(point at)

    component Capsule: Rectangle {
        height: 34
        radius: 17
        color: Ink.wash(0.08)
        border.color: Ink.wash(0.07)
    }
    component ToolIcon: Item {
        id: tool
        property string icon
        property bool active: true
        property bool checked: false
        signal clicked()
        width: 36; height: 30
        Rectangle {
            anchors.centerIn: parent
            width: 32; height: 28; radius: 14
            color: tool.checked ? Ink.wash(0.16) : (hover.hovered && tool.active ? Ink.wash(0.08) : "transparent")
        }
        Kirigami.Icon {
            anchors.centerIn: parent
            width: 18; height: 18
            source: tool.icon
            isMask: true
            color: Ink.text
            opacity: tool.active ? 0.9 : 0.3
        }
        HoverHandler { id: hover }
        TapHandler { enabled: tool.active; onTapped: tool.clicked() }
    }

    Row {
        id: left
        x: 2
        anchors.verticalCenter: parent.verticalCenter
        spacing: 8
        Capsule {
            width: navRow.width + 4
            Row {
                id: navRow
                x: 2
                anchors.verticalCenter: parent.verticalCenter
                ToolIcon { icon: "go-previous-symbolic"; active: toolbar.canBack; onClicked: toolbar.back() }
                ToolIcon { icon: "go-next-symbolic"; active: toolbar.canForward; onClicked: toolbar.forward() }
            }
        }
        Kirigami.Icon {
            visible: toolbar.titleIcon !== ""
            anchors.verticalCenter: parent.verticalCenter
            width: visible ? 18 : 0; height: 18
            source: toolbar.titleIcon
            isMask: true
            color: Ink.accent
        }
        Text {
            anchors.verticalCenter: parent.verticalCenter
            text: toolbar.title
            color: Ink.text
            font.pixelSize: 14  // as wide as macOS's title (Inter runs wider than SF Pro)
            font.weight: Font.Bold
            width: Math.min(implicitWidth, toolbar.width - right.width - 140)
            elide: Text.ElideRight
        }
    }

    Row {
        id: right
        anchors.right: parent.right
        anchors.rightMargin: 9
        anchors.verticalCenter: parent.verticalCenter
        spacing: 18
        Capsule {
            width: viewRow.width + 4
            Row {
                id: viewRow
                x: 2
                anchors.verticalCenter: parent.verticalCenter
                Repeater {
                    model: [
                        { mode: "icon", icon: "view-list-icons-symbolic" },
                        { mode: "list", icon: "view-list-symbolic" },
                        { mode: "column", icon: "view-file-columns-symbolic" },
                        { mode: "gallery", icon: "view-preview-symbolic" },
                    ]
                    delegate: ToolIcon {
                        required property var modelData
                        icon: modelData.icon
                        checked: toolbar.viewMode === modelData.mode
                        onClicked: toolbar.viewChosen(modelData.mode)
                    }
                }
            }
        }
        Capsule {
            width: groupIcon.width + 4
            // A grid and a chevron, as on macOS.
            ToolIcon {
                id: groupIcon
                x: 2
                width: 44
                anchors.verticalCenter: parent.verticalCenter
                icon: "view-list-icons-symbolic"
                onClicked: toolbar.groupMenu(mapToItem(toolbar, width / 2, height))
                Kirigami.Icon {
                    anchors.right: parent.right; anchors.rightMargin: 3
                    anchors.verticalCenter: parent.verticalCenter
                    width: 10; height: 10
                    source: "arrow-down-symbolic"
                    isMask: true
                    color: Ink.text
                }
            }
        }
        Capsule {
            width: actionRow.width + 4
            Row {
                id: actionRow
                x: 2
                anchors.verticalCenter: parent.verticalCenter
                ToolIcon { icon: "document-share-symbolic"; active: false }
                ToolIcon { icon: "tag-symbolic"; active: false }
                ToolIcon {
                    icon: "view-more-horizontal-symbolic"
                    onClicked: toolbar.actionMenu(mapToItem(toolbar, width / 2, height))
                }
            }
        }
        // Search: a round button that opens into a field, as on macOS.
        Capsule {
            id: searchBox
            readonly property bool open: search.activeFocus || search.text !== ""
            width: open ? 180 : 34
            Behavior on width { NumberAnimation { duration: 160; easing.type: Easing.OutCubic } }
            clip: true
            TapHandler { enabled: !searchBox.open; onTapped: search.forceActiveFocus() }
            Kirigami.Icon {
                x: searchBox.open ? 11 : 8
                anchors.verticalCenter: parent.verticalCenter
                width: searchBox.open ? 15 : 18; height: width
                source: "search-symbolic"
                isMask: true
                color: searchBox.open ? Ink.wash(0.6) : Ink.text
            }
            TextInput {
                id: search
                x: 32
                opacity: searchBox.open ? 1 : 0
                width: 180 - 44
                anchors.verticalCenter: parent.verticalCenter
                color: Ink.text
                font.pixelSize: 13
                clip: true
                selectByMouse: true
                Text {
                    visible: !search.text && !search.activeFocus
                    text: qsTr("Search")
                    color: Ink.wash(0.45)
                    font: search.font
                }
                Keys.onEscapePressed: { text = ""; focus = false; }
            }
        }
    }
}
