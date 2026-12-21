// SPDX-License-Identifier: GPL-3.0-or-later
// Menus are drawn inside Pantry's windows, so the glass behind them (Tahoe's
// Liquid Glass blur, as behind About This Computer) is asked for by each
// window: open menus list themselves here, windows add their rectangles to
// their glass.
pragma Singleton
import QtQuick

QtObject {
    property var menus: []
    property int revision: 0
    function add(menu) { if (menus.indexOf(menu) < 0) menus.push(menu); revision++; }
    function remove(menu) { const i = menus.indexOf(menu); if (i >= 0) menus.splice(i, 1); revision++; }
    function moved() { revision++; }
    // The glass for the menus open in this window.
    function surfaces(win) {
        revision;   // re-evaluated whenever a menu opens, closes or moves
        const list = [];
        for (const menu of menus) {
            const back = menu.background;
            if (!back || back.hostWindow !== win || !menu.visible) continue;
            const p = back.mapToItem(null, 0, 0);
            list.push({ x: Math.round(p.x), y: Math.round(p.y), width: Math.round(back.width),
                        height: Math.round(back.height), radius: back.radius });
        }
        return list;
    }
}
