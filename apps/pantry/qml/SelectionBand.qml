// SPDX-License-Identifier: GPL-3.0-or-later
// Drag in empty space to draw Pantry's selection box. Shift or Ctrl adds
// to the current selection.
import QtQuick
import org.kde.kirigami as Kirigami

MouseArea {
    id: band
    property var view
    property var itemAt       // (x, y) -> row or -1, in view coordinates
    property var rowsIn       // (rect) -> [rows], in view coordinates
    signal emptyClicked(point at, int button)
    acceptedButtons: Qt.LeftButton | Qt.RightButton
    property point start
    property bool active: false
    property var base: []

    onPressed: mouse => {
        if (itemAt(mouse.x, mouse.y) >= 0) { mouse.accepted = false; return; }
        start = Qt.point(mouse.x, mouse.y);
        base = (mouse.modifiers & (Qt.ShiftModifier | Qt.ControlModifier)) ? view.selection.rows.slice() : [];
        view.forceActiveFocus();
    }
    onPositionChanged: mouse => {
        if (!pressed || !(pressedButtons & Qt.LeftButton)) return;
        if (!active && Math.hypot(mouse.x - start.x, mouse.y - start.y) < 4) return;
        active = true;
        rect.x = Math.min(start.x, mouse.x);
        rect.y = Math.min(start.y, mouse.y);
        rect.width = Math.abs(mouse.x - start.x);
        rect.height = Math.abs(mouse.y - start.y);
        const rows = base.slice();
        for (const r of rowsIn(Qt.rect(rect.x, rect.y, rect.width, rect.height)))
            if (rows.indexOf(r) < 0) rows.push(r);
        view.selection.rows = rows;
    }
    onReleased: mouse => {
        if (!active) emptyClicked(Qt.point(mouse.x, mouse.y), mouse.button);
        active = false;
    }

    Rectangle {
        id: rect
        visible: band.active
        z: 100
        color: Qt.rgba(Kirigami.Theme.highlightColor.r, Kirigami.Theme.highlightColor.g, Kirigami.Theme.highlightColor.b, 0.18)
        border.color: Qt.rgba(Kirigami.Theme.highlightColor.r, Kirigami.Theme.highlightColor.g, Kirigami.Theme.highlightColor.b, 0.8)
        border.width: 1
    }
}
