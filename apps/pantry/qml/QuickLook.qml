// SPDX-License-Identifier: GPL-3.0-or-later
// Quick Look: Space shows a floating glass preview of the selected item -
// pictures at full size, text files' contents, others a large icon and
// their details. Space or Esc closes; arrow keys step through the folder.
import QtQuick
import QtQuick.Controls as QQC2
import QtQuick.Window
import org.kde.kirigami as Kirigami
import org.kde.mac.tahoe.launcher as Native

Window {
    id: look
    property var item: null          // a FolderModel row map
    signal step(int delta)
    flags: Qt.Dialog | Qt.FramelessWindowHint
    color: "transparent"
    width: 760
    height: 560
    title: item ? item.name : ""

    readonly property bool isImage: !!item && /^image\//.test(item.mimeType)
    readonly property bool isText: !!item && !item.isDir && (/^text\//.test(item.mimeType)
        || /json|xml|javascript|x-shellscript|x-desktop|toml|yaml/.test(item.mimeType))
    readonly property string text: isText ? host.readText(item.url) : ""

    function toggle(target) {
        if (visible) { close(); return; }
        item = target;
        show();
        requestActivate();
    }

    Native.ControlGlass {
        window: look
        maskWindow: false
        surfaces: [{ x: 0, y: 0, width: look.width, height: look.height, radius: 22 }]
    }
    Rectangle {
        anchors.fill: parent
        radius: 22
        color: Ink.tint(0.82)
        border.color: Ink.wash(0.12)
    }

    Item {
        anchors.fill: parent
        focus: true
        Keys.onPressed: event => {
            if (event.key === Qt.Key_Space || event.key === Qt.Key_Escape) { look.close(); event.accepted = true; }
            else if (event.key === Qt.Key_Right || event.key === Qt.Key_Down) { look.step(1); event.accepted = true; }
            else if (event.key === Qt.Key_Left || event.key === Qt.Key_Up) { look.step(-1); event.accepted = true; }
        }

        // Header: close, the name, and Open With.
        Item {
            id: header
            width: parent.width
            height: 48
            DragHandler { target: null; onActiveChanged: if (active) look.startSystemMove() }
            Rectangle {
                x: 18
                anchors.verticalCenter: parent.verticalCenter
                width: 13; height: 13; radius: 6.5
                color: "#ff5f57"
                TapHandler { onTapped: look.close() }
            }
            Text {
                anchors.centerIn: parent
                width: Math.min(implicitWidth, parent.width - 320)
                elide: Text.ElideMiddle
                text: look.item ? look.item.name : ""
                color: Ink.text
                font.pixelSize: 13
                font.weight: Font.DemiBold
            }
            Rectangle {
                readonly property string app: look.item && !look.item.isDir ? host.defaultAppName(look.item.mimeType) : ""
                visible: app !== "" || (look.item && look.item.isDir)
                anchors.right: parent.right
                anchors.rightMargin: 14
                anchors.verticalCenter: parent.verticalCenter
                width: openText.implicitWidth + 24
                height: 26
                radius: 13
                color: openHover.hovered ? Ink.wash(0.18) : Ink.wash(0.1)
                Text {
                    id: openText
                    anchors.centerIn: parent
                    text: look.item && look.item.isDir ? qsTr("Open") : qsTr("Open with %1").arg(parent.app)
                    color: Ink.text
                    font.pixelSize: 12
                }
                HoverHandler { id: openHover }
                TapHandler { onTapped: { host.open(look.item.url); look.close(); } }
            }
        }

        // Body.
        Item {
            anchors.fill: parent
            anchors.topMargin: header.height
            anchors.margins: 16
            Image {
                anchors.fill: parent
                visible: look.isImage
                source: look.isImage ? look.item.url : ""
                asynchronous: true
                fillMode: Image.PreserveAspectFit
                smooth: true
                mipmap: true
            }
            QQC2.ScrollView {
                anchors.fill: parent
                visible: look.isText
                QQC2.TextArea {
                    readOnly: true
                    text: look.text
                    color: Ink.text
                    font.family: "monospace"
                    font.pixelSize: 12
                    wrapMode: TextEdit.Wrap
                    background: null
                }
            }
            Column {
                anchors.centerIn: parent
                visible: !look.isImage && !look.isText
                spacing: 10
                FileIcon {
                    anchors.horizontalCenter: parent.horizontalCenter
                    width: 220; height: 220
                    url: look.item ? look.item.url : ""
                    iconName: look.item ? look.item.iconName : ""
                    mimeType: look.item ? look.item.mimeType : ""
                    preview: look.item ? !look.item.isDir : false
                }
                Text {
                    anchors.horizontalCenter: parent.horizontalCenter
                    text: look.item ? look.item.name : ""
                    color: Ink.text
                    font.pixelSize: 17
                    font.weight: Font.DemiBold
                }
                Text {
                    anchors.horizontalCenter: parent.horizontalCenter
                    text: look.item ? look.item.kind + (look.item.isDir ? "" : " – " + look.item.sizeText) : ""
                    color: Ink.wash(0.55)
                    font.pixelSize: 13
                }
                Text {
                    anchors.horizontalCenter: parent.horizontalCenter
                    text: look.item ? qsTr("Modified: %1").arg(look.item.modifiedText) : ""
                    color: Ink.wash(0.55)
                    font.pixelSize: 13
                }
            }
        }
    }
}
