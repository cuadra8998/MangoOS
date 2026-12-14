// SPDX-License-Identifier: GPL-3.0-or-later
// Icon view: large icons with names under them; the selection is a soft
// rounded tile behind the icon and a blue capsule behind the name. Drag in
// empty space for a selection box; drag items out (or onto folders) to move.
import QtQuick
import QtQuick.Controls as QQC2
import org.kde.kirigami as Kirigami

GridView {
    id: grid
    property var selection
    property var folderModel
    // "Show item info" ("3 items" under folders): off in windows, as on macOS.
    property bool showItemInfo: false
    signal activated(int row)
    signal contextMenu(int row, point at)
    readonly property real iconSize: 64
    cellWidth: Math.max(104, width / Math.max(1, Math.floor(width / 104)))
    cellHeight: 116  // macOS 26, 64-point icons
    clip: true
    // Mouse and touchpad drags select or move files; scrolling is the wheel's.
    interactive: false
    boundsBehavior: Flickable.StopAtBounds
    topMargin: 10
    QQC2.ScrollBar.vertical: QQC2.ScrollBar {}
    WheelHandler {
        // Touchpads too (by default only mice reach a WheelHandler).
        acceptedDevices: PointerDevice.Mouse | PointerDevice.TouchPad
        onWheel: event => {
            const delta = event.pixelDelta.y !== 0 ? event.pixelDelta.y : event.angleDelta.y / 2;
            grid.contentY = Math.max(grid.originY - grid.topMargin,
                Math.min(grid.contentY - delta, grid.originY + grid.contentHeight - grid.height));
        }
    }

    // ---- Selection box --------------------------------------------------------
    SelectionBand {
        id: band
        // On the view itself, under its contents (not inside them).
        parent: grid
        anchors.fill: parent
        view: grid
        z: -1
        itemAt: (x, y) => grid.indexAt(x + grid.contentX, y + grid.contentY)
        rowsIn: rect => {
            const rows = [];
            for (let r = 0; r < grid.count; ++r) {
                const item = grid.itemAtIndex(r);
                if (!item) continue;
                const p = item.mapToItem(grid, 0, 0);
                const box = Qt.rect(p.x + (item.width - grid.iconSize - 12) / 2, p.y, grid.iconSize + 12, item.height - 6);
                if (box.x < rect.x + rect.width && box.x + box.width > rect.x && box.y < rect.y + rect.height && box.y + box.height > rect.y)
                    rows.push(r);
            }
            return rows;
        }
        onEmptyClicked: (at, button) => {
            grid.selection.clear();
            if (button === Qt.RightButton) grid.contextMenu(-1, at);
        }
    }

    delegate: Item {
        id: cell
        required property int index
        required property string name
        required property url url
        required property string iconName
        required property bool isDir
        required property string mimeType
        required property var tags
        required property string itemInfo
        required property string glyph
        readonly property bool selected: grid.selection.has(index)
        width: grid.cellWidth
        height: grid.cellHeight
        Rectangle {
            x: (parent.width - width) / 2
            y: 2
            width: grid.iconSize + 12
            height: grid.iconSize + 12
            radius: 8
            color: cell.selected || drop.containsDrag ? Ink.wash(0.12) : "transparent"
        }
        FileIcon {
            id: icon
            x: (parent.width - width) / 2
            y: 8
            width: grid.iconSize
            height: grid.iconSize
            url: cell.url
            iconName: cell.iconName
            mimeType: cell.mimeType
            glyph: cell.glyph
            // macOS shows plain folders, not previews of what's inside.
            preview: !cell.isDir
            opacity: dragger.dragging && cell.selected ? 0.45 : 1
        }
        Rectangle {
            anchors.horizontalCenter: parent.horizontalCenter
            y: icon.y + icon.height + 7
            width: Math.min(label.contentWidth + 10, cell.width - 6)
            height: label.contentHeight + 4
            radius: 5
            color: cell.selected ? Kirigami.Theme.highlightColor : "transparent"
        }
        TagDots {
            tags: cell.tags
            anchors.right: label.left
            anchors.rightMargin: -Math.max(0, (label.width - label.contentWidth) / 2) + 3
            y: label.y + 3
        }
        Text {
            id: label
            anchors.horizontalCenter: parent.horizontalCenter
            y: icon.y + icon.height + 9
            width: cell.width - 12
            horizontalAlignment: Text.AlignHCenter
            text: cell.name
            color: Ink.text
            font.pixelSize: 12
            wrapMode: Text.Wrap
            maximumLineCount: 2
            elide: Text.ElideMiddle
        }
        Text {
            visible: grid.showItemInfo && cell.itemInfo !== ""
            anchors.horizontalCenter: parent.horizontalCenter
            y: label.y + label.contentHeight + 1
            text: cell.itemInfo
            color: Qt.lighter(Kirigami.Theme.highlightColor, 1.35)
            font.pixelSize: 11
        }
        // Folders take drops.
        FolderDrop { id: drop; anchors.fill: parent; enabled: cell.isDir && !cell.selected; target: cell.url }
        ItemDragger {
            id: dragger
            anchors.fill: parent
            row: cell.index
            selection: grid.selection
            folderModel: grid.folderModel
            dragIcon: icon
            onItemClicked: (modifiers, button, at) => {
                if (button === Qt.RightButton) {
                    if (!cell.selected) grid.selection.only(cell.index);
                    grid.contextMenu(cell.index, cell.mapToItem(grid, at.x, at.y));
                    return;
                }
                grid.selection.click(cell.index, modifiers);
                grid.forceActiveFocus();
            }
            onItemDoubleClicked: grid.activated(cell.index)
        }
    }
}
