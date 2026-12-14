// SPDX-License-Identifier: GPL-3.0-or-later
// Gallery view: a large preview of the selected file with its information
// on the right, and a strip of thumbnails along the bottom.
import QtQuick
import QtQuick.Controls as QQC2
import org.kde.kirigami as Kirigami

Item {
    id: gallery
    property var model
    property var selection
    signal activated(int row)
    signal contextMenu(int row, point at)

    readonly property int current: selection.current >= 0 ? selection.current : (model && model.count > 0 ? 0 : -1)
    readonly property var item: current >= 0 && model ? model.get(current) : null
    // Opens on the first file, like macOS.
    Connections {
        target: gallery.model
        function onCountChanged() { if (gallery.visible && gallery.selection.current < 0 && gallery.model.count > 0) gallery.selection.only(0); }
    }
    onVisibleChanged: if (visible && selection.current < 0 && model && model.count > 0) selection.only(0)

    // ---- The big preview -------------------------------------------------------
    Item {
        id: stage
        anchors.left: parent.left
        anchors.right: info.left
        anchors.top: parent.top
        anchors.bottom: strip.top
        anchors.margins: 20
        FileIcon {
            anchors.centerIn: parent
            width: Math.min(parent.width, parent.height)
            height: width
            url: gallery.item ? gallery.item.url : ""
            iconName: gallery.item ? gallery.item.iconName : ""
            mimeType: gallery.item ? gallery.item.mimeType : ""
            preview: gallery.item ? !gallery.item.isDir : false
        }
        TapHandler { onDoubleTapped: if (gallery.current >= 0) gallery.activated(gallery.current) }
    }

    // ---- Information -------------------------------------------------------------
    Column {
        id: info
        anchors.right: parent.right
        anchors.top: parent.top
        anchors.rightMargin: 16
        anchors.topMargin: 20
        width: 230
        spacing: 4
        visible: !!gallery.item
        Text {
            width: parent.width
            text: gallery.item ? gallery.item.name : ""
            wrapMode: Text.WrapAnywhere
            maximumLineCount: 3
            elide: Text.ElideMiddle
            color: Ink.text
            font.pixelSize: 15
            font.weight: Font.DemiBold
        }
        Text {
            text: gallery.item ? gallery.item.kind + " – " + gallery.item.sizeText : ""
            color: Ink.wash(0.55)
            font.pixelSize: 12
        }
        Item { width: 1; height: 14 }
        Text { text: qsTr("Information"); color: Ink.text; font.pixelSize: 13; font.weight: Font.DemiBold }
        Rectangle { width: parent.width; height: 1; color: Ink.wash(0.1) }
        Row {
            width: parent.width
            Text { width: parent.width / 2; text: qsTr("Modified"); color: Ink.wash(0.55); font.pixelSize: 12 }
            Text {
                width: parent.width / 2
                horizontalAlignment: Text.AlignRight
                text: gallery.item ? gallery.item.modifiedText : ""
                elide: Text.ElideRight
                color: Ink.text
                font.pixelSize: 12
            }
        }
    }

    // ---- The strip -----------------------------------------------------------------
    ListView {
        id: strip
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.bottom: parent.bottom
        anchors.bottomMargin: 8
        height: 78
        orientation: ListView.Horizontal
        spacing: 6
        leftMargin: 12
        rightMargin: 12
        clip: true
        interactive: false
        model: gallery.model
        currentIndex: gallery.current
        highlightFollowsCurrentItem: false
        onCurrentIndexChanged: positionViewAtIndex(currentIndex, ListView.Contain)
        WheelHandler {
            // Touchpads too (by default only mice reach a WheelHandler).
            acceptedDevices: PointerDevice.Mouse | PointerDevice.TouchPad
            onWheel: event => {
                const delta = event.pixelDelta.x || event.pixelDelta.y || (event.angleDelta.y || event.angleDelta.x) / 2;
                strip.contentX = Math.max(strip.originX - strip.leftMargin,
                    Math.min(strip.contentX - delta, strip.originX + strip.contentWidth - strip.width + strip.rightMargin));
            }
        }
        delegate: Item {
            id: thumb
            required property int index
            required property url url
            required property string iconName
            required property string mimeType
            required property bool isDir
            readonly property bool selected: gallery.selection.has(index)
            width: 66
            height: strip.height
            Rectangle {
                anchors.centerIn: parent
                width: 64; height: 64
                radius: 8
                color: "transparent"
                border.width: thumb.selected ? 3 : 0
                border.color: Kirigami.Theme.highlightColor
            }
            FileIcon {
                id: thumbIcon
                anchors.centerIn: parent
                width: 54; height: 54
                url: thumb.url
                iconName: thumb.iconName
                mimeType: thumb.mimeType
                preview: !thumb.isDir
            }
            ItemDragger {
                anchors.fill: parent
                row: index
                selection: gallery.selection
                folderModel: gallery.model
                dragIcon: thumbIcon
                onItemClicked: (modifiers, button, at) => {
                    if (button === Qt.RightButton) {
                        if (!thumb.selected) gallery.selection.only(thumb.index);
                        gallery.contextMenu(thumb.index, thumb.mapToItem(gallery, at.x, at.y));
                        return;
                    }
                    gallery.selection.click(thumb.index, modifiers);
                    gallery.forceActiveFocus();
                }
                onItemDoubleClicked: gallery.activated(thumb.index)
            }
        }
    }
}
