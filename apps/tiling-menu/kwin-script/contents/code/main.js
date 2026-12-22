// SPDX-License-Identifier: GPL-3.0-or-later
// MangoOS: the layouts of macOS 26's green-button menu, as KWin shortcuts
// ("MangoOS Tiling: Left" and so on). The menu (apps/tiling-menu) runs them
// for the window whose green button was held, which is then the active one;
// they can also be given keys in System Settings > Shortcuts.

function tileable(w) {
    return w && w.normalWindow && !w.noBorder && !w.minimized && !w.specialWindow;
}

// The other windows on the same display and desktop, most recently used first.
function others(w) {
    const list = [];
    const order = workspace.stackingOrder;
    for (let i = order.length - 1; i >= 0; --i) {
        const o = order[i];
        if (o === w || !tileable(o) || o.output !== w.output) continue;
        if (!o.onAllDesktops && o.desktops.indexOf(workspace.currentDesktop) < 0) continue;
        list.push(o);
    }
    return list;
}

// ---- The layouts (also in System Settings > Shortcuts, under KWin) ----

function act(name, fn) {
    registerShortcut("MangoOS Tiling: " + name, "MangoOS: " + name, "", () => {
        const w = workspace.activeWindow;
        if (!tileable(w) && !(w && w.fullScreen)) return;
        fn(w);
    });
}

// KWin's own quick tiles, so a tiled window behaves as KWin's do (dragged
// out, it returns to its size before).
function tile(w, how) {
    if (w.fullScreen) w.fullScreen = false;
    workspace.activeWindow = w;
    workspace["slotWindowQuickTile" + how]();
}

function arrange(w, mine, theirs) {
    const rest = others(w);
    theirs.forEach((how, i) => { if (rest[i]) tile(rest[i], how); });
    tile(w, mine);
}

act("Left", w => tile(w, "Left"));
act("Right", w => tile(w, "Right"));
act("Top", w => tile(w, "Top"));
act("Bottom", w => tile(w, "Bottom"));
act("Fill", w => {
    if (w.fullScreen) w.fullScreen = false;
    w.setMaximize(true, true);
    workspace.activeWindow = w;
});
act("Left & Right", w => arrange(w, "Left", ["Right"]));
act("Left & Quarters", w => arrange(w, "Left", ["TopRight", "BottomRight"]));
act("Quarters", w => arrange(w, "TopLeft", ["TopRight", "BottomLeft", "BottomRight"]));
act("Full Screen", w => { w.fullScreen = true; workspace.activeWindow = w; });
act("Exit Full Screen", w => { w.fullScreen = false; workspace.activeWindow = w; });
// macOS puts the window in a full screen space beside another; KDE has no
// such spaces, so it takes that half of the screen.
act("Left of Screen", w => tile(w, "Left"));
act("Right of Screen", w => tile(w, "Right"));
for (let i = 0; i < 6; ++i) {
    act("Move to Display " + (i + 1), w => {
        const screen = workspace.screens[i];
        if (screen && screen !== w.output) workspace.sendClientToScreen(w, screen);
    });
}
