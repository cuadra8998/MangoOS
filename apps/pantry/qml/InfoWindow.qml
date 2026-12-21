// SPDX-License-Identifier: GPL-3.0-or-later
// Get Info: one small window per item, with the macOS sections.
import QtQuick
import QtQuick.Controls as QQC2
import QtQuick.Layouts
import QtQuick.Window
import org.kde.kirigami as Kirigami
import org.kde.mac.tahoe.launcher as Native

Window {
    id: info
    required property var item          // a FolderModel row map
    readonly property var details: host.info(item.url)
    property string sizeText: item.isDir ? qsTr("Calculating…") : item.sizeText
    property var tags: host.tags(item.url)
    flags: Qt.Window | Qt.FramelessWindowHint
    color: "transparent"
    width: 300
    height: Math.min(Screen.height - 80, column.implicitHeight + 64)
    title: qsTr("%1 Info").arg(item.name)
    visible: true

    Component.onCompleted: if (item.isDir) host.measure(item.url)
    Connections {
        target: host
        function onMeasured(url, bytes, items) {
            if (String(url) !== String(info.item.url)) return;
            info.sizeText = qsTr("%1 bytes for %2 items").arg(Number(bytes).toLocaleString(Qt.locale(), "f", 0)).arg(items);
        }
        function onTagsChanged() { info.tags = host.tags(info.item.url); }
    }

    Native.ControlGlass {
        window: info
        maskWindow: false
        surfaces: [{ x: 0, y: 0, width: info.width, height: info.height, radius: 18 }]
    }
    Rectangle {
        anchors.fill: parent
        radius: 18
        color: Ink.tint(0.86)
        border.color: Ink.wash(0.12)
    }
    Item {
        width: parent.width
        height: 38
        DragHandler { target: null; onActiveChanged: if (active) info.startSystemMove() }
        Rectangle {
            x: 16; anchors.verticalCenter: parent.verticalCenter
            width: 13; height: 13; radius: 6.5
            color: "#ff5f57"
            TapHandler { onTapped: info.close() }
        }
        Text {
            anchors.centerIn: parent
            width: Math.min(implicitWidth, parent.width - 80)
            elide: Text.ElideMiddle
            text: info.title
            color: Ink.text
            font.pixelSize: 13
            font.weight: Font.DemiBold
        }
    }

    component Section: Text {
        color: Ink.text
        font.pixelSize: 12
        font.weight: Font.DemiBold
        topPadding: 10
    }
    component Field: RowLayout {
        property string label
        property string value
        width: column.width
        spacing: 6
        Text { Layout.preferredWidth: 78; horizontalAlignment: Text.AlignRight; text: parent.label; color: Ink.wash(0.55); font.pixelSize: 11 }
        Text { Layout.fillWidth: true; text: parent.value; wrapMode: Text.WrapAnywhere; color: Ink.text; font.pixelSize: 11 }
    }

    QQC2.ScrollView {
        anchors.fill: parent
        anchors.topMargin: 40
        anchors.margins: 14
        Column {
            id: column
            width: info.width - 28
            spacing: 4
            Row {
                spacing: 10
                FileIcon {
                    width: 48; height: 48
                    url: info.item.url
                    iconName: info.item.iconName
                    mimeType: info.item.mimeType
                    preview: !info.item.isDir
                }
                Column {
                    width: column.width - 58
                    anchors.verticalCenter: parent.verticalCenter
                    Text { width: parent.width; text: info.item.name; elide: Text.ElideMiddle; color: Ink.text; font.pixelSize: 14; font.weight: Font.DemiBold }
                    Text { text: info.sizeText; color: Ink.wash(0.55); font.pixelSize: 11 }
                    Text { text: qsTr("Modified: %1").arg(info.item.modifiedText); color: Ink.wash(0.55); font.pixelSize: 11 }
                }
            }
            TagDots { tags: info.tags; size: 12; topPadding: 6 }
            Rectangle { width: parent.width; height: 1; color: Ink.wash(0.1) }
            Section { text: qsTr("General:") }
            Field { label: qsTr("Kind:"); value: info.item.kind }
            Field { label: qsTr("Size:"); value: info.sizeText }
            Field { label: qsTr("Where:"); value: info.details.where ?? "" }
            Field { label: qsTr("Created:"); value: info.details.created ?? "" }
            Field { label: qsTr("Modified:"); value: info.details.modified ?? "" }
            Field { visible: !info.item.isDir; label: qsTr("Last opened:"); value: info.details.opened ?? "" }
            Section { text: qsTr("Name & Extension:") }
            QQC2.TextField {
                width: parent.width
                text: info.item.name
                onAccepted: if (text !== info.item.name) host.rename(info.item.url, text)
            }
            Section { text: qsTr("Sharing & Permissions:") }
            Field { label: qsTr("Owner:"); value: info.details.owner ?? "" }
            Field { label: qsTr("You can:"); value: info.details.writable ? qsTr("Read & Write") : qsTr("Read only") }
        }
    }
}
