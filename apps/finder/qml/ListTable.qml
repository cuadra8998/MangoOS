// SPDX-License-Identifier: GPL-3.0-or-later
// List view: Name, Date Modified, Size and Kind columns; click a column
// header to sort by it, click again to reverse.
import QtQuick
import QtQuick.Controls as QQC2
import org.kde.kirigami as Kirigami

Item {
    id: table
    property var model
    property var selection
    property var folderModel: model
    signal activated(int row)
    signal contextMenu(int row, point at)

    readonly property var columns: [
        { key: "name", title: qsTr("Name"), width: Math.max(200, table.width - 470) },
        { key: "modified", title: qsTr("Date Modified"), width: 200 },
        { key: "size", title: qsTr("Size"), width: 90 },
        { key: "kind", title: qsTr("Kind"), width: 180 },
    ]

    Row {
        id: header
        height: 28
        x: 12
        Repeater {
            model: table.columns
            delegate: Item {
                required property var modelData
                required property int index
                width: modelData.width
                height: header.height
                readonly property bool sorted: table.model.sortKey === modelData.key
                Text {
                    x: 8
                    anchors.verticalCenter: parent.verticalCenter
                    text: parent.modelData.title
                    color: Ink.wash(parent.sorted ? 0.85 : 0.55)
                    font.pixelSize: 12
                    font.weight: parent.sorted ? Font.DemiBold : Font.Normal
                }
                Kirigami.Icon {
                    visible: parent.sorted
                    anchors.right: parent.right
                    anchors.rightMargin: 10
                    anchors.verticalCenter: parent.verticalCenter
                    width: 10; height: 10
                    source: table.model.descending ? "arrow-down-symbolic" : "arrow-up-symbolic"
                    isMask: true
                    color: Ink.wash(0.6)
                }
                Rectangle {
                    visible: parent.index > 0
                    width: 1; height: 14
                    anchors.verticalCenter: parent.verticalCenter
                    color: Ink.wash(0.12)
                }
                TapHandler {
                    onTapped: {
                        if (table.model.sortKey === parent.modelData.key) table.model.descending = !table.model.descending;
                        else { table.model.sortKey = parent.modelData.key; table.model.descending = parent.modelData.key === "modified"; }
                    }
                }
            }
        }
    }
    Rectangle { anchors.top: header.bottom; width: parent.width; height: 1; color: Ink.wash(0.08) }

    ListView {
        id: rows
        anchors.fill: parent
        anchors.topMargin: header.height + 2
        clip: true
        model: table.model
        boundsBehavior: Flickable.StopAtBounds
        // Drags select or move files; the wheel scrolls.
        interactive: false
        QQC2.ScrollBar.vertical: QQC2.ScrollBar {}
        WheelHandler {
            // Touchpads too (by default only mice reach a WheelHandler).
            acceptedDevices: PointerDevice.Mouse | PointerDevice.TouchPad
            onWheel: event => {
                const delta = event.pixelDelta.y !== 0 ? event.pixelDelta.y : event.angleDelta.y / 2;
                rows.contentY = Math.max(rows.originY, Math.min(rows.contentY - delta, rows.originY + rows.contentHeight - rows.height));
            }
        }
        readonly property var selection: table.selection
        SelectionBand {
            parent: rows
            anchors.fill: parent
            z: -1
            view: rows
            itemAt: (x, y) => rows.indexAt(x + rows.contentX, y + rows.contentY)
            rowsIn: rect => {
                const out = [];
                const first = Math.max(0, Math.floor((rect.y + rows.contentY) / 26));
                const last = Math.min(rows.count - 1, Math.floor((rect.y + rect.height + rows.contentY) / 26));
                for (let r = first; r <= last; ++r) out.push(r);
                return out;
            }
            onEmptyClicked: (at, button) => {
                table.selection.clear();
                if (button === Qt.RightButton) table.contextMenu(-1, rows.mapToItem(table, at.x, at.y));
            }
        }
        delegate: Item {
            id: row
            required property int index
            required property string name
            required property url url
            required property string iconName
            required property string modifiedText
            required property string sizeText
            required property string kind
            readonly property bool selected: table.selection.has(index)
            required property bool isDir
            required property var tags
            width: rows.width
            height: 26
            Rectangle {
                anchors.fill: parent
                anchors.leftMargin: 8
                anchors.rightMargin: 8
                radius: 6
                color: row.selected ? Kirigami.Theme.highlightColor
                    : rowDrop.containsDrag ? Ink.wash(0.14)
                    : (row.index % 2 ? Ink.wash(0.035) : "transparent")
            }
            Row {
                x: 12
                height: parent.height
                Item {
                    width: table.columns[0].width
                    height: parent.height
                    FileIcon {
                        id: rowIcon
                        x: 8
                        anchors.verticalCenter: parent.verticalCenter
                        width: 18; height: 18
                        url: row.url
                        iconName: row.iconName
                        preview: false
                    }
                    TagDots {
                        id: rowTags
                        anchors.right: parent.right
                        anchors.rightMargin: 10
                        anchors.verticalCenter: parent.verticalCenter
                        tags: row.tags
                    }
                    Text {
                        anchors.left: rowIcon.right
                        anchors.leftMargin: 8
                        anchors.right: rowTags.left
                        anchors.rightMargin: 8
                        anchors.verticalCenter: parent.verticalCenter
                        text: row.name
                        elide: Text.ElideMiddle
                        color: Ink.text
                        font.pixelSize: 13
                    }
                }
                Repeater {
                    model: [row.modifiedText, row.sizeText, row.kind]
                    delegate: Text {
                        required property string modelData
                        required property int index
                        width: table.columns[index + 1].width
                        leftPadding: 8
                        rightPadding: 8
                        anchors.verticalCenter: parent.verticalCenter
                        text: modelData
                        elide: Text.ElideRight
                        horizontalAlignment: index === 1 ? Text.AlignRight : Text.AlignLeft
                        color: row.selected ? "#ffffff" : Ink.wash(0.6)
                        font.pixelSize: 13
                    }
                }
            }
            FolderDrop { id: rowDrop; anchors.fill: parent; enabled: row.isDir && !row.selected; target: row.url }
            ItemDragger {
                anchors.fill: parent
                row: index   // the delegate's index (own "row" property shadows the id)
                selection: table.selection
                folderModel: table.folderModel
                dragIcon: rowIcon
                onItemClicked: (modifiers, button, at) => {
                    if (button === Qt.RightButton) {
                        if (!row.selected) table.selection.only(row.index);
                        table.contextMenu(row.index, row.mapToItem(table, at.x, at.y));
                        return;
                    }
                    table.selection.click(row.index, modifiers);
                    rows.forceActiveFocus();
                }
                onItemDoubleClicked: table.activated(row.index)
            }
        }
    }
}
