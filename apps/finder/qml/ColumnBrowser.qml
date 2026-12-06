// SPDX-License-Identifier: GPL-3.0-or-later
// Column view: each folder you click opens in a new column to the right;
// selecting a file shows its preview and information in a last column.
import QtQuick
import QtQuick.Controls as QQC2
import org.kde.kirigami as Kirigami
import org.mangoos.finder

Flickable {
    id: browser
    property url rootUrl
    signal activated(url url, bool isDir)
    signal contextMenu(var items, point at)

    // One folder URL per column; column 0 is the window's folder.
    property var columns: [rootUrl]
    onRootUrlChanged: { columns = [rootUrl]; preview = null; }
    // The selected file shown in the preview column (a FolderModel row map).
    property var preview: null
    // The deepest column holding a selection; Finder's actions apply there.
    property int activeColumn: 0
    readonly property real columnWidth: 230

    function selectedItems() {
        const column = repeater.itemAt(activeColumn);
        return column ? column.selectedItems() : [];
    }
    function openIn(columnIndex, item) {
        activeColumn = columnIndex;
        const next = columns.slice(0, columnIndex + 1);
        for (let i = columnIndex + 1; i < repeater.count; ++i) repeater.itemAt(i)?.selection.clear();
        if (item && item.isDir) { next.push(item.url); preview = null; }
        else preview = item;
        columns = next;
        Qt.callLater(() => browser.contentX = Math.max(0, browser.contentWidth - browser.width));
    }

    contentWidth: row.width
    contentHeight: height
    clip: true
    interactive: false
    flickableDirection: Flickable.HorizontalFlick
    boundsBehavior: Flickable.StopAtBounds
    QQC2.ScrollBar.horizontal: QQC2.ScrollBar {}
    WheelHandler {
        // Touchpads too (by default only mice reach a WheelHandler).
        acceptedDevices: PointerDevice.Mouse | PointerDevice.TouchPad
        // Sideways swipes scroll between columns.
        orientation: Qt.Horizontal
        onWheel: event => {
            const delta = event.pixelDelta.x !== 0 ? event.pixelDelta.x : event.angleDelta.x / 2;
            browser.contentX = Math.max(0, Math.min(browser.contentX - delta, browser.contentWidth - browser.width));
        }
    }

    Row {
        id: row
        height: browser.height
        Repeater {
            id: repeater
            model: browser.columns
            delegate: Item {
                id: column
                required property url modelData
                required property int index
                property alias selection: columnSelection
                width: browser.columnWidth
                height: row.height
                function selectedItems() { return columnSelection.rows.map(r => folder.get(r)); }

                FolderModel { id: folder; url: column.modelData }
                Selection { id: columnSelection }
                FolderDrop { anchors.fill: parent; target: column.modelData }

                ListView {
                    id: list
                    anchors.fill: parent
                    anchors.rightMargin: 1
                    anchors.topMargin: 4
                    model: folder
                    clip: true
                    interactive: false
                    boundsBehavior: Flickable.StopAtBounds
                    QQC2.ScrollBar.vertical: QQC2.ScrollBar {}
                    WheelHandler {
                        // Touchpads too (by default only mice reach a WheelHandler).
                        acceptedDevices: PointerDevice.Mouse | PointerDevice.TouchPad
                        onWheel: event => {
                            const delta = event.pixelDelta.y !== 0 ? event.pixelDelta.y : event.angleDelta.y / 2;
                            list.contentY = Math.max(list.originY, Math.min(list.contentY - delta, list.originY + list.contentHeight - list.height));
                        }
                    }
                    delegate: Item {
                        id: entry
                        required property int index
                        required property string name
                        required property url url
                        required property string iconName
                        required property bool isDir
                        readonly property bool selected: columnSelection.has(index)
                        width: list.width
                        height: 24
                        Rectangle {
                            anchors.fill: parent
                            anchors.leftMargin: 6
                            anchors.rightMargin: 6
                            radius: 6
                            // Accent in the active column, grey along the path.
                            color: entry.selected ? (column.index === browser.activeColumn ? Kirigami.Theme.highlightColor : Ink.wash(0.14))
                                : entryDrop.containsDrag ? Ink.wash(0.14) : "transparent"
                        }
                        FileIcon {
                            id: entryIcon
                            x: 12
                            anchors.verticalCenter: parent.verticalCenter
                            width: 16; height: 16
                            url: entry.url
                            iconName: entry.iconName
                            preview: false
                        }
                        Text {
                            anchors.left: entryIcon.right
                            anchors.leftMargin: 7
                            anchors.right: chevron.left
                            anchors.rightMargin: 4
                            anchors.verticalCenter: parent.verticalCenter
                            text: entry.name
                            elide: Text.ElideMiddle
                            color: Ink.text
                            font.pixelSize: 13
                        }
                        Text {
                            id: chevron
                            anchors.right: parent.right
                            anchors.rightMargin: 14
                            anchors.verticalCenter: parent.verticalCenter
                            visible: entry.isDir
                            text: "›"
                            color: Ink.wash(0.55)
                            font.pixelSize: 15
                        }
                        FolderDrop { id: entryDrop; anchors.fill: parent; enabled: entry.isDir && !entry.selected; target: entry.url }
                        ItemDragger {
                            anchors.fill: parent
                            row: index
                            selection: columnSelection
                            folderModel: folder
                            dragIcon: entryIcon
                            onItemClicked: (modifiers, button, at) => {
                                if (button === Qt.RightButton) {
                                    if (!entry.selected) { columnSelection.only(entry.index); browser.openIn(column.index, folder.get(entry.index)); }
                                    browser.contextMenu(column.selectedItems(), entry.mapToItem(browser, at.x, at.y));
                                    return;
                                }
                                columnSelection.click(entry.index, modifiers);
                                browser.openIn(column.index, columnSelection.count === 1 ? folder.get(entry.index) : null);
                                browser.forceActiveFocus();
                            }
                            onItemDoubleClicked: if (!entry.isDir) browser.activated(entry.url, false)
                        }
                    }
                }
                Rectangle { anchors.right: parent.right; width: 1; height: parent.height; color: Ink.wash(0.08) }
            }
        }

        // The preview column for a selected file.
        Item {
            visible: !!browser.preview
            width: visible ? Math.max(280, browser.width - repeater.count * browser.columnWidth) : 0
            height: row.height
            FileIcon {
                id: big
                anchors.horizontalCenter: parent.horizontalCenter
                y: 30
                width: Math.min(220, parent.width - 40)
                height: width
                url: browser.preview ? browser.preview.url : ""
                iconName: browser.preview ? browser.preview.iconName : ""
                mimeType: browser.preview ? browser.preview.mimeType : ""
            }
            Column {
                anchors.top: big.bottom
                anchors.topMargin: 16
                anchors.horizontalCenter: parent.horizontalCenter
                width: Math.min(260, parent.width - 30)
                spacing: 4
                Text {
                    width: parent.width
                    horizontalAlignment: Text.AlignHCenter
                    text: browser.preview ? browser.preview.name : ""
                    wrapMode: Text.WrapAnywhere
                    maximumLineCount: 2
                    elide: Text.ElideMiddle
                    color: Ink.text
                    font.pixelSize: 15
                    font.weight: Font.DemiBold
                }
                Text {
                    width: parent.width
                    horizontalAlignment: Text.AlignHCenter
                    text: browser.preview ? browser.preview.kind + " – " + browser.preview.sizeText : ""
                    color: Ink.wash(0.55)
                    font.pixelSize: 12
                }
                Item { width: 1; height: 12 }
                Text {
                    text: qsTr("Information")
                    color: Ink.text
                    font.pixelSize: 13
                    font.weight: Font.DemiBold
                }
                Rectangle { width: parent.width; height: 1; color: Ink.wash(0.1) }
                Row {
                    width: parent.width
                    Text { width: parent.width / 2; text: qsTr("Modified"); color: Ink.wash(0.55); font.pixelSize: 12 }
                    Text {
                        width: parent.width / 2
                        horizontalAlignment: Text.AlignRight
                        text: browser.preview ? browser.preview.modifiedText : ""
                        elide: Text.ElideRight
                        color: Ink.text
                        font.pixelSize: 12
                    }
                }
            }
        }
    }
}
