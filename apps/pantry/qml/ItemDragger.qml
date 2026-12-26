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
    }
    onPositionChanged: mouse => {
        if (!(pressedButtons & Qt.LeftButton) || moved) return;
        if (Math.hypot(mouse.x - pressAt.x, mouse.y - pressAt.y) < 6) return;
        moved = true;
        if (!selection.has(row)) selection.only(row);
        const urls = selection.rows.map(r => String(folderModel.get(r).url));
        // The icon's picture is taken only now that a drag starts. Taking it
        // on every press crashed Pantry: a double-click that opens a folder
        // destroys the icon while the render thread is still grabbing it.
        const start = image => {
            dragger.dragging = true;
            host.startDrag(urls, image);
            dragger.dragging = false;
        };
        // Start once this mouse event is done; exec() runs until the drop.
        if (!dragIcon || !dragIcon.grabToImage(result => Qt.callLater(() => start(result.image)), Qt.size(64, 64)))
            Qt.callLater(() => start(undefined));
    }
    onReleased: mouse => {
        if (moved) return;
        dragger.itemClicked(mouse.modifiers, mouse.button, Qt.point(mouse.x, mouse.y));
    }
    onDoubleClicked: mouse => { if (mouse.button === Qt.LeftButton) dragger.itemDoubleClicked(); }
}
