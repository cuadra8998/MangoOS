// SPDX-License-Identifier: GPL-3.0-or-later
// Click, double-click and drag for one item. Dragging carries the whole
// selection (or just this item) as file URLs, to Pantry or any other app.
// The drag itself runs in C++ (host.startDrag), which also hands the files
// to the document portal so sandboxed apps (Flatpaks) can take them.
import QtQuick

MouseArea {
    id: dragger
    property int row: -1
    property var selection
    property var folderModel
    property Item dragIcon
    property bool dragging: false
    property var grab: null
    signal itemClicked(int modifiers, int button, point at)
    signal itemDoubleClicked()
    acceptedButtons: Qt.LeftButton | Qt.RightButton
    property point pressAt
    // Where the press was, in window coordinates (the desktop moves icons by it).
    property point pressScene
    property bool moved: false

    onPressed: mouse => {
        pressAt = Qt.point(mouse.x, mouse.y);
        pressScene = mapToItem(null, mouse.x, mouse.y);
        moved = false;
        // Grab the icon now so the drag can show it.
        if (mouse.button === Qt.LeftButton && dragIcon)
            dragIcon.grabToImage(result => dragger.grab = result, Qt.size(64, 64));
    }
    onPositionChanged: mouse => {
        if (!(pressedButtons & Qt.LeftButton) || moved) return;
        if (Math.hypot(mouse.x - pressAt.x, mouse.y - pressAt.y) < 6) return;
        moved = true;
        if (!selection.has(row)) selection.only(row);
        const urls = selection.rows.map(r => String(folderModel.get(r).url));
        // Start once this mouse event is done; exec() runs until the drop.
        Qt.callLater(() => {
            dragger.dragging = true;
            host.startDrag(urls, dragger.grab ? dragger.grab.image : undefined);
            dragger.dragging = false;
        });
    }
    onReleased: mouse => {
        if (moved) return;
        dragger.itemClicked(mouse.modifiers, mouse.button, Qt.point(mouse.x, mouse.y));
    }
    onDoubleClicked: mouse => { if (mouse.button === Qt.LeftButton) dragger.itemDoubleClicked(); }
}
