// SPDX-License-Identifier: GPL-3.0-or-later
// Pantry's selection: click, Ctrl-click to toggle, Shift-click for a range.
import QtQuick

QtObject {
    id: selection
    property var rows: []
    property int anchor: -1
    property int current: -1
    readonly property int count: rows.length

    function has(row) { return rows.indexOf(row) >= 0; }
    function clear() { rows = []; anchor = -1; current = -1; }
    function only(row) { rows = row >= 0 ? [row] : []; anchor = row; current = row; }
    function toggle(row) {
        const list = rows.slice();
        const at = list.indexOf(row);
        if (at >= 0) list.splice(at, 1); else list.push(row);
        rows = list;
        anchor = row;
        current = row;
    }
    function range(row) {
        if (anchor < 0) { only(row); return; }
        const list = [];
        for (let r = Math.min(anchor, row); r <= Math.max(anchor, row); ++r) list.push(r);
        rows = list;
        current = row;
    }
    function click(row, modifiers) {
        if (modifiers & Qt.ShiftModifier) range(row);
        else if (modifiers & Qt.ControlModifier) toggle(row);
        else only(row);
    }
    function all(count) {
        const list = [];
        for (let r = 0; r < count; ++r) list.push(r);
        rows = list;
    }
}
