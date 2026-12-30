// SPDX-License-Identifier: GPL-3.0-or-later
// MangoOS Dock - the macOS Dock in one layer-shell window. The window is a
// full-width transparent strip; only the glass (and the magnified icons
// while hovering, and an open menu) take input. Magnification, resizing,
// reordering and the glass shapes are all animated here, in one window, so
// nothing has to stay in sync with anything else.
//
// Order, like macOS: apps | divider | Downloads, minimized windows, Trash.
import QtQuick
import QtQuick.Window
import QtQuick.Effects
import org.kde.layershell as LayerShell
import org.kde.kirigami as Kirigami
import org.kde.taskmanager as TaskManager
import org.kde.pipewire as PipeWire
import org.kde.mac.tahoe.launcher as Native

Window {
    id: dock

    // Light or dark, live: the Dock follows the system appearance itself
    // (apps don't reload their palette while running). Text, menu and
    // panel glass tints, and see-through overlays.
    QtObject {
        id: ink
        property bool dark: host.darkAppearance()
        readonly property color text: dark ? "white" : "#1d1d1f"
        function panel(alpha) { return dark ? Qt.rgba(0.12, 0.12, 0.13, alpha) : Qt.rgba(0.97, 0.97, 0.98, alpha); }
        function wash(alpha) { return dark ? Qt.rgba(1, 1, 1, alpha) : Qt.rgba(0, 0, 0, alpha * 0.85); }
    }
    Connections {
        target: host
        function onLaunchersChanged() {
            const list = host.launchers();
            if (JSON.stringify(list) !== JSON.stringify(tasksModel.launcherList)) tasksModel.launcherList = list;
        }
        function onAppearanceChanged() {
            ink.dark = host.darkAppearance();
            iconRefresh.step = 0;
            iconRefresh.restart();
        }
    }
    // Icons are drawn once and kept; after a light/dark switch (which also
    // changes the icon theme, a moment later) redraw them from the current
    // theme by nudging their size by a pixel, as hovering does. A few times,
    // to catch the icon theme arriving late.
    property int iconNudge: 0
    Timer { id: nudgeBack; interval: 80; onTriggered: dock.iconNudge = 0 }
    Timer {
        id: iconRefresh
        property int step: 0
        readonly property var delays: [350, 1200, 3500]
        interval: delays[Math.min(step, delays.length - 1)]
        onTriggered: {
            dock.iconNudge = 1;
            nudgeBack.restart();
            if (++step < delays.length) restart();
        }
    }
    color: "transparent"
    visible: true
    width: Screen.width
    height: 640

    // ---- Settings (mangoosrc [Dock], live) ----------------------------------
    function sane(value, fallback, low, high) {
        const n = Number(value);
        return isFinite(n) ? Math.max(low, Math.min(high, n)) : fallback;
    }
    // iconSize is the visible squircle size. It changes live while the
    // divider is dragged; committedIconSize is what reserves screen space.
    property real iconSize: sane(host.value("IconSize", 48), 48, 16, maxIconSize)
    property real committedIconSize: iconSize
    property real magnification: sane(host.value("Magnification", 2.0), 2.0, 1.0, 2.6)
    property bool autohide: String(host.value("Autohide", "false")) === "true"
    property bool animateLaunch: String(host.value("AnimateLaunch", "true")) !== "false"
    property bool indicators: String(host.value("Indicators", "true")) !== "false"
    readonly property bool magnifyEnabled: magnification > 1.01
    // The Downloads stack (macOS's options).
    property string stackSort: String(host.value("StackSort", "added"))
    property string stackDisplay: String(host.value("StackDisplay", "stack"))
    property string stackView: String(host.value("StackView", "auto"))
    property var downloads: []
    function refreshDownloads() { downloads = host.folderEntries(host.downloadsUrl, stackSort, 60); }
    onStackSortChanged: refreshDownloads()
    Component.onCompleted: refreshDownloads()
    // Saved, and applied at once: the settings file's change notice can be
    // lost when the file is replaced, which left the menu's choice unshown.
    function setStack(key, value) {
        host.setValue(key, value);
        if (key === "StackSort") stackSort = value;
        else if (key === "StackDisplay") stackDisplay = value;
        else if (key === "StackView") stackView = value;
    }
    Connections {
        target: host
        function onDownloadsChanged() { dock.refreshDownloads(); }
        function onSettingsChanged() {
            if (!dock.resizing) {
                dock.iconSize = dock.sane(host.value("IconSize", 48), 48, 16, dock.maxIconSize);
                dock.committedIconSize = dock.iconSize;
            }
            dock.magnification = dock.sane(host.value("Magnification", 2.0), 2.0, 1.0, 2.6);
            dock.autohide = String(host.value("Autohide", "false")) === "true";
            dock.stackSort = String(host.value("StackSort", "added"));
            dock.stackDisplay = String(host.value("StackDisplay", "stack"));
            dock.stackView = String(host.value("StackView", "auto"));
            dock.animateLaunch = String(host.value("AnimateLaunch", "true")) !== "false";
            dock.indicators = String(host.value("Indicators", "true")) !== "false";
        }
    }

    // ---- Largest size that fits ------------------------------------------------
    // The Dock never grows past the screen's sides (a margin each side), and
    // stays a sensible share of the screen's height: 128 at most, as on macOS.
    readonly property real maxIconSize: {
        const n = Math.max(1, itemCount);
        // Width per pixel of icon size: icons, the divider, gaps, end padding.
        const units = (n - (separatorIndex >= 0 ? 1 : 0)) + (separatorIndex >= 0 ? 0.3 : 0) + 0.31 * (n - 1) + 2 * 0.37;
        const byWidth = (Screen.width - 2 * 24) / units;
        const byHeight = Screen.height * 0.075;
        return Math.max(16, Math.floor(Math.min(128, byWidth, byHeight)));
    }
    // More apps open: shrink to fit (the saved size comes back when they close).
    onMaxIconSizeChanged: {
        if (resizing) return;
        const wanted = sane(host.value("IconSize", 48), 48, 16, maxIconSize);
        if (Math.abs(wanted - iconSize) >= 1) { iconSize = wanted; committedIconSize = wanted; }
    }

    // ---- macOS proportions (measured from macOS 26 footage) -----------------
    readonly property real dockHeight: Math.round(iconSize * 1.6)
    readonly property real gap: iconSize * 0.31
    readonly property real endPadding: iconSize * 0.37
    readonly property real separatorWidth: iconSize * 0.3
    readonly property int bottomGap: 5
    readonly property real cornerRadius: Math.round(dockHeight * 0.4)
    // Auto-hide slides the whole Dock below the screen edge.
    property real hideOffset: autohide && !revealed ? dockHeight + bottomGap + 4 : 0
    Behavior on hideOffset { NumberAnimation { duration: 260; easing.type: Easing.OutCubic } }
    property bool revealed: false
    readonly property real glassTop: height - bottomGap - dockHeight + hideOffset
    readonly property real iconBottom: glassTop + (dockHeight + iconSize) / 2

    LayerShell.Window.scope: "dock"
    LayerShell.Window.layer: LayerShell.Window.LayerTop
    LayerShell.Window.anchors: LayerShell.Window.AnchorBottom | LayerShell.Window.AnchorLeft | LayerShell.Window.AnchorRight
    LayerShell.Window.exclusionZone: autohide ? 0 : Math.round(committedIconSize * 1.6) + bottomGap
    LayerShell.Window.keyboardInteractivity: LayerShell.Window.KeyboardInteractivityNone

    // Global position of a point in this window (a layer surface does not
    // know its own position, but it is anchored to the bottom of the screen).
    function toGlobal(x, y) {
        return Qt.point(Screen.virtualX + x, Screen.virtualY + Screen.height - height + y);
    }

    // ---- Apps ----------------------------------------------------------------
    TaskManager.VirtualDesktopInfo { id: desktopInfo }
    TaskManager.ActivityInfo { id: activityInfo }
    TaskManager.TasksModel {
        id: tasksModel
        groupMode: TaskManager.TasksModel.GroupApplications
        groupInline: false
        sortMode: TaskManager.TasksModel.SortManual
        separateLaunchers: false
        launchInPlace: true
        filterByVirtualDesktop: false
        filterByScreen: false
        filterByActivity: true
        activity: activityInfo.currentActivity
        virtualDesktop: desktopInfo.currentDesktop
        launcherList: host.launchers()
    }
    function saveLaunchers() {
        tasksModel.syncLaunchers();
        host.setLaunchers(tasksModel.launcherList);
    }

    // Minimized windows sit beside the Trash, newest on the right.
    TaskManager.TasksModel {
        id: windowsModel
        groupMode: TaskManager.TasksModel.GroupDisabled
        filterByVirtualDesktop: true
        filterByActivity: true
        filterByScreen: false
        activity: activityInfo.currentActivity
        virtualDesktop: desktopInfo.currentDesktop
    }
    property var minimizedOrder: []
    // macOS opens a minimized window's slot while the Genie flows into it,
    // and closes it again as the window leaves: 0 = closed, 1 = open.
    property var slotFactor: ({})
    property var slotTarget: ({})
    // macOS 26 (measured): the gap opens in the first ~0.2 s with an
    // ease-out, then the window pours into it; the whole Genie is ~0.4 s.
    // The gap opens (or closes) in half the Genie's time, so it keeps pace
    // with the window at any animation speed.
    readonly property int slotDuration: Math.max(120, Math.round(genieDuration * 0.5))
    // KWin's Genie length (its setting times the animation speed), read again
    // now and then in case it's changed in System Settings.
    property int genieDuration: host.genieDuration()
    Timer { interval: 5000; repeat: true; running: true; onTriggered: dock.genieDuration = host.genieDuration() }
    function updateMinimized(wid, minimized) {
        if (!wid) return;
        const order = minimizedOrder.slice();
        const at = order.indexOf(wid);
        const factor = Object.assign({}, slotFactor), target = Object.assign({}, slotTarget);
        const closing = Object.assign({}, closeAt);
        if (minimized) {
            if (at < 0) { order.push(wid); factor[wid] = 0; }
            target[wid] = 1;
            delete closing[wid];
        } else if (at >= 0) {
            // As on macOS, the window rises out of its slot: the slot stays
            // open while the Genie leaves it, then closes behind the window.
            closing[wid] = Date.now() + Math.round(genieDuration * 0.55);
            closeAt = closing;
            slotCloser.start();
            publishTimer.restart();
            return;
        } else {
            return;
        }
        closeAt = closing;
        minimizedOrder = order;
        slotFactor = factor;
        slotTarget = target;
        slotAnimator.start();
        publishTimer.restart();
    }
    property var closeAt: ({})
    Timer {
        id: slotCloser
        interval: 16
        repeat: true
        onTriggered: {
            const now = Date.now(), closing = Object.assign({}, dock.closeAt), target = Object.assign({}, dock.slotTarget);
            let changed = false;
            for (const wid of Object.keys(closing)) {
                if (closing[wid] > now) continue;
                target[wid] = 0;
                delete closing[wid];
                changed = true;
            }
            dock.closeAt = closing;
            if (changed) { dock.slotTarget = target; slotAnimator.start(); }
            if (Object.keys(closing).length === 0) stop();
        }
    }
    Timer {
        id: slotAnimator
        interval: 16
        repeat: true
        onTriggered: {
            const step = interval / dock.slotDuration;
            const factor = Object.assign({}, dock.slotFactor);
            let order = dock.minimizedOrder, moving = false, removed = false;
            for (const wid of Object.keys(dock.slotTarget)) {
                const goal = dock.slotTarget[wid], now = factor[wid] ?? goal;
                const next = goal > now ? Math.min(goal, now + step) : Math.max(goal, now - step);
                factor[wid] = next;
                if (next !== goal) moving = true;
                else if (goal === 0) { order = order.filter(w => w !== wid); delete factor[wid]; removed = true; }
            }
            if (removed) {
                const target = Object.assign({}, dock.slotTarget);
                for (const wid of Object.keys(target)) if (!(wid in factor)) delete target[wid];
                dock.slotTarget = target;
                dock.minimizedOrder = order;
            }
            dock.slotFactor = factor;
            if (!moving) { stop(); publishTimer.restart(); }
        }
    }
    function slotOpen(i) {
        if (kindAt(i) !== "minimized") return 1;
        const t = slotFactor[minimizedOrder[i - minimizedStart]] ?? 1;
        return 1 - Math.pow(1 - t, 3); // ease-out
    }

    // ---- Slots -----------------------------------------------------------------
    readonly property int taskCount: taskRepeater.count
    readonly property int minimizedCount: minimizedOrder.length
    readonly property int separatorIndex: taskCount
    readonly property int downloadsIndex: taskCount + 1
    readonly property int minimizedStart: taskCount + 2
    readonly property int trashIndex: minimizedStart + minimizedCount
    readonly property int itemCount: trashIndex + 1
    function kindAt(i) {
        if (i < 0 || i >= itemCount) return "";
        if (i < taskCount) return "task";
        if (i === separatorIndex) return "separator";
        if (i === downloadsIndex) return "downloads";
        if (i === trashIndex) return "trash";
        return "minimized";
    }

    // ---- Layout ----------------------------------------------------------------
    property real pointerX: -1
    property real strength: 0
    Behavior on strength { NumberAnimation { duration: 160; easing.type: Easing.OutCubic } }
    property bool resizing: false
    property int dragIndex: -1
    property point dragPoint
    readonly property bool dragging: dragIndex >= 0
    // Dragged well above the Dock, a kept app shows "Remove" and comes off
    // when dropped (with a poof if it isn't running).
    readonly property var dragItem: dragging ? taskRepeater.itemAt(dragIndex) : null
    readonly property bool dragPinned: !!dragItem && !!dragItem.launcherUrl
        && tasksModel.launcherPosition(dragItem.launcherUrl) >= 0
    readonly property bool dragRemoves: dragPinned && !isRequired(dragItem.launcherUrl) && dragPoint.y < glassTop - iconSize * 1.2
    // Pantry and Launchpad: always the first two, can't be moved or removed.
    readonly property int requiredCount: 2
    function isRequired(url) {
        return /^preferred:\/\/filemanager|org\.mangoos\.(Pantry|Launchpad)\.desktop|mac-tahoe-liquid-kde\.apps\.desktop/.test(String(url || ""));
    }

    readonly property var layout: {
        const v = iconSize, n = itemCount;
        const base = [], gaps = [];
        for (let i = 0; i < n; ++i) {
            const open = slotOpen(i);
            base.push((i === separatorIndex ? separatorWidth : v) * open);
            gaps.push(i > 0 ? gap * open : 0);
        }
        const gapTotal = gaps.reduce((a, b) => a + b, 0);
        const baseTotal = base.reduce((a, b) => a + b, 0) + gapTotal + 2 * endPadding;
        let x = (width - baseTotal) / 2 + endPadding;
        const centers = [];
        for (let i = 0; i < n; ++i) { x += gaps[i]; centers.push(x + base[i] / 2); x += base[i]; }
        // Cosine falloff about three icons wide, from the unmagnified layout.
        const radius = (v + gap) * 3;
        const peak = magnifyEnabled && !resizing && !dragging ? (magnification - 1) * strength : 0;
        const scales = [], widths = [];
        for (let i = 0; i < n; ++i) {
            let s = 1;
            if (i !== separatorIndex && peak > 0) {
                const d = Math.abs(centers[i] - pointerX) / radius;
                if (d < 1) s = 1 + peak * (Math.cos(Math.PI * d) + 1) / 2;
            }
            scales.push(s);
            widths.push(base[i] * s);
        }
        // A nearly full-width Dock can't spread past the screen's sides: as on
        // macOS, magnification gives way so every icon stays on screen.
        const room = width - 2 * 24;
        const spread = widths.reduce((a, b) => a + b, 0) + gapTotal + 2 * endPadding;
        if (spread > room && spread > baseTotal) {
            const keep = Math.max(0, (room - baseTotal) / (spread - baseTotal));
            for (let i = 0; i < n; ++i) {
                widths[i] = base[i] + (widths[i] - base[i]) * keep;
                scales[i] = 1 + (scales[i] - 1) * keep;
            }
        }
        // The glass widens to hold the spread icons, centred like macOS.
        const total = widths.reduce((a, b) => a + b, 0) + gapTotal + 2 * endPadding;
        const glassX = (width - total) / 2;
        x = glassX + endPadding;
        const xs = [];
        for (let i = 0; i < n; ++i) { x += gaps[i]; xs.push(x); x += widths[i]; }
        return { x: xs, w: widths, base: centers, glassX: glassX, glassWidth: total,
                 top: iconBottom - v * Math.max(...scales) };
    }
    function indexAt(px) {
        for (let i = 0; i < itemCount; ++i) {
            const left = layout.x[i] - gap / 2, right = layout.x[i] + layout.w[i] + gap / 2;
            if (px >= left && px < right) return i;
        }
        return -1;
    }
    readonly property int hoveredIndex: strength > 0.3 && !resizing && !dragging && !menu.open ? indexAt(pointerX) : -1

    // ---- Glass and input region ---------------------------------------------
    Native.ControlGlass {
        window: dock
        surfaces: {
            const list = [];
            const glass = { x: Math.round(dock.layout.glassX), y: Math.round(dock.glassTop),
                            width: Math.round(dock.layout.glassWidth), height: Math.round(dock.dockHeight),
                            radius: dock.cornerRadius };
            if (dock.hideOffset < dock.dockHeight) list.push(glass);
            if (dock.autohide && !dock.revealed)
                list.push({ x: 0, y: dock.height - 2, width: dock.width, height: 2, glass: false });
            if (dock.strength > 0.01 || dock.resizing || dock.dragging) {
                // While magnified or dragging, the space above the glass keeps
                // the pointer (input only, no glass).
                const top = Math.max(0, Math.round(Math.min(dock.layout.top - 44, dock.dragging ? dock.dragPoint.y - dock.iconSize : 1e9)));
                list.push({ x: glass.x, y: top, width: glass.width, height: Math.max(1, glass.y - top), glass: false });
            }
            if (stack.open) {
                const r = stack.panelRect;
                list.push(stack.mode === "fan"
                    ? { x: Math.round(r.x), y: Math.round(r.y), width: Math.round(r.width), height: Math.round(r.height), glass: false }
                    : { x: Math.round(r.x), y: Math.round(r.y), width: Math.round(r.width), height: Math.round(r.height), radius: 18 });
                list.push({ x: 0, y: 0, width: dock.width, height: dock.height, glass: false });
            }
            if (menu.open) {
                for (const r of menu.subEntries.length ? [menu.mainRect, menu.subRect] : [menu.mainRect])
                    list.push({ x: Math.round(r.x), y: Math.round(r.y), width: Math.round(r.width),
                                height: Math.round(r.height), radius: 12 });
                // A click anywhere along the Dock's strip closes the menu.
                list.push({ x: 0, y: 0, width: dock.width, height: dock.height, glass: false });
            }
            return list;
        }
    }

    // ---- Genie targets ----------------------------------------------------------
    // Windows minimize into their slot beside the Trash; a window that is not
    // minimized yet targets the next free slot (where the Trash is now).
    Timer {
        id: publishTimer
        interval: 250
        repeat: false
        onTriggered: {
            for (let i = 0; i < windowRepeater.count; ++i) windowRepeater.itemAt(i)?.publish();
        }
    }
    Timer { interval: 1500; repeat: true; running: true; onTriggered: publishTimer.restart() }
    onIconSizeChanged: publishTimer.restart()
    onItemCountChanged: publishTimer.restart()

    // ---- Pointer --------------------------------------------------------------
    MouseArea {
        id: pointer
        anchors.fill: parent
        hoverEnabled: true
        acceptedButtons: Qt.LeftButton | Qt.MiddleButton | Qt.RightButton
        property real resizeStartY: 0
        property real resizeStartSize: 0
        // A click only counts if the button went down and up on the same
        // item without dragging - never after resizing or reordering.
        property int pressIndex: -1
        property point pressPoint
        property bool clickValid: false
        onPositionChanged: mouse => {
            if (pressed && Math.hypot(mouse.x - pressPoint.x, mouse.y - pressPoint.y) > 6)
                clickValid = false;
            if (dock.resizing) {
                // Drag up to grow; the Dock is 1.6 icons tall, so follow the edge.
                const size = resizeStartSize + (resizeStartY - mouse.y) / 1.6;
                if (isFinite(size)) dock.iconSize = Math.max(16, Math.min(dock.maxIconSize, size));
                return;
            }
            if (pressed && !dock.dragging && (mouse.buttons & Qt.LeftButton) && !clickValid
                    && dock.kindAt(pressIndex) === "task") {
                const pressed = taskRepeater.itemAt(pressIndex);
                if (!pressed || !dock.isRequired(pressed.launcherUrl)) dock.dragIndex = pressIndex;
            }
            if (dock.dragging) {
                dock.dragPoint = Qt.point(mouse.x, mouse.y);
                // Reorder live as the icon passes its neighbours.
                const target = dock.indexAt(mouse.x);
                if (target >= dock.requiredCount && target < dock.taskCount && target !== dock.dragIndex
                        && mouse.y > dock.glassTop - dock.iconSize) {
                    tasksModel.move(dock.dragIndex, target);
                    dock.dragIndex = target;
                }
                return;
            }
            // macOS keeps the Dock magnified, frozen, while a menu or stack is open.
            if (menu.open || stack.open) return;
            dock.pointerX = mouse.x;
            if (dock.autohide && !dock.revealed) dock.revealed = true;
            if (dock.strength < 1) dock.strength = 1;
            hideTimer.stop();
        }
        onExited: dock.pointerLeft()
        // A touch that's taken away (a swipe to a gesture, say) never sends a
        // release.
        onCanceled: dock.pointerLeft()
        // A finger on the touchscreen magnifies the Dock as the pointer does,
        // but never "leaves" it: Qt keeps the pointer where the finger came
        // off, so there'd be no onExited and the Dock would stay magnified.
        // The finger lifting counts as leaving (2026-12-30).
        PointHandler {
            acceptedDevices: PointerDevice.TouchScreen
            onActiveChanged: if (!active) Qt.callLater(dock.pointerLeft)
        }
        onPressed: mouse => {
            if (menu.open) { menu.close(); clickValid = false; return; }
            if (stack.open) { stack.close(); clickValid = false; return; }
            pressIndex = dock.indexAt(mouse.x);
            pressPoint = Qt.point(mouse.x, mouse.y);
            clickValid = true;
            if (mouse.button === Qt.LeftButton && pressIndex === dock.separatorIndex) {
                clickValid = false;
                dock.resizing = true;
                dock.strength = 0;
                resizeStartY = mouse.y;
                resizeStartSize = dock.iconSize;
            }
        }
        onReleased: mouse => {
            if (dock.dragging) {
                const item = dock.dragItem;
                if (dock.dragRemoves) {
                    if (!item.isWindow) {
                        puff.play(dock.dragPoint.x, dock.dragPoint.y);
                        host.playSound("mangoos-dock-poof");
                    }
                    tasksModel.requestRemoveLauncher(item.launcherUrl);
                }
                dock.dragIndex = -1;
                dock.saveLaunchers();
                clickValid = false;
                return;
            }
            if (!dock.resizing) return;
            clickValid = false;
            dock.resizing = false;
            const size = dock.sane(Math.round(dock.iconSize), dock.committedIconSize, 16, dock.maxIconSize);
            dock.iconSize = size;
            dock.committedIconSize = size;
            host.setValue("IconSize", size);
        }
        onClicked: mouse => {
            const i = dock.indexAt(mouse.x);
            if (!clickValid || i !== pressIndex) return;
            clickValid = false;
            if (mouse.button === Qt.RightButton) { dock.openMenu(i); return; }
            dock.activate(i, mouse.button === Qt.MiddleButton);
        }
        onPressAndHold: mouse => {
            // macOS opens the menu on a long press too.
            if (clickValid && pressIndex >= 0 && pressIndex !== dock.separatorIndex) {
                clickValid = false;
                dock.openMenu(pressIndex);
            }
        }
        cursorShape: !dock.resizing && dock.indexAt(mouseX) === dock.separatorIndex ? Qt.SizeVerCursor : Qt.ArrowCursor
    }
    Timer { id: hideTimer; interval: 600; onTriggered: if (!menu.open) dock.revealed = false }
    // The pointer (or a finger) left the Dock: magnification ends, unless
    // a resize, a drag, a menu or a stack holds it.
    function pointerLeft() {
        if (dock.resizing || dock.dragging || menu.open || stack.open) return;
        dock.strength = 0;
        if (dock.autohide && !menu.open) hideTimer.restart();
    }

    // macOS bounces an app's icon from the click until its window shows.
    // Plasma reports a start only briefly, on a row of its own, and not at
    // all for some launches, so the Dock keeps track itself.
    property var launching: ({})
    function setLaunching(key, on) {
        if (!key || !!launching[key] === on) return;
        const next = Object.assign({}, launching);
        if (on) next[key] = Date.now(); else delete next[key];
        launching = next;
    }
    Timer {
        // An app that never opens a window (or fails) stops after 15 s.
        interval: 1000; repeat: true; running: Object.keys(dock.launching).length > 0
        onTriggered: {
            for (const key in dock.launching)
                if (Date.now() - dock.launching[key] > 15000) dock.setLaunching(key, false);
        }
    }

    function activate(i, middle) {
        switch (kindAt(i)) {
        case "trash": host.openUrl("trash:/"); return;
        case "downloads": stack.open = true; return;
        case "minimized": {
            const w = windowItem(minimizedOrder[i - minimizedStart]);
            if (w) windowsModel.requestActivate(windowsModel.makeModelIndex(w.index));
            return;
        }
        case "task": {
            const index = tasksModel.makeModelIndex(i);
            const item = taskRepeater.itemAt(i);
            if (item && dock.animateLaunch && !item.isLaunchpad && (middle || (!item.isWindow && !item.isPantry)))
                dock.setLaunching(String(item.launcherUrl || item.appId), true);
            if (middle) { tasksModel.requestNewInstance(index); return; }
            if (item && item.isWindow && item.isActive && !item.isGroup) tasksModel.requestToggleMinimized(index);
            else if (item && item.isGroup && !item.isActive) bringForward(index);
            else tasksModel.requestActivate(index);
            return;
        }
        }
    }
    // macOS: clicking an app with several windows brings them all forward,
    // the one used last on top (and focused). Minimized ones stay in the
    // Dock, unless every window is minimized: then the last used comes back.
    // (Plasma's model does nothing when asked to activate a whole group.)
    function bringForward(group) {
        const role = TaskManager.AbstractTasksModel;
        const windows = [];
        for (let row = 0; row < tasksModel.rowCount(group); ++row) {
            const child = tasksModel.makeModelIndex(group.row, row);
            windows.push({
                index: child,
                minimized: tasksModel.data(child, role.IsMinimized) === true,
                last: Number(tasksModel.data(child, role.LastActivated) || 0)
            });
        }
        windows.sort((a, b) => a.last - b.last);   // oldest first, last used last
        const open = windows.filter(w => !w.minimized);
        if (open.length === 0) {
            if (windows.length) tasksModel.requestActivate(windows[windows.length - 1].index);
            return;
        }
        for (const w of open)
            tasksModel.requestActivate(w.index);
    }
    function windowItem(wid) {
        for (let i = 0; i < windowRepeater.count; ++i) {
            const w = windowRepeater.itemAt(i);
            if (w && w.wid === wid) return w;
        }
        return null;
    }

    // ---- Dropping onto the Dock -------------------------------------------------
    DropArea {
        anchors.fill: parent
        keys: ["text/uri-list"]
        onEntered: drag => { dock.pointerX = drag.x; dock.strength = 1; }
        onPositionChanged: drag => { dock.pointerX = drag.x; }
        onExited: dock.strength = 0
        onDropped: drop => {
            const i = dock.indexAt(drop.x);
            const urls = drop.urls.map(u => String(u));
            if (dock.kindAt(i) === "trash") {
                host.moveToTrash(urls);
            } else {
                for (const url of urls)
                    if (url.endsWith(".desktop") || url.startsWith("applications:")) tasksModel.requestAddLauncher(url);
                dock.saveLaunchers();
            }
            dock.strength = 0;
            drop.accept(Qt.CopyAction);
        }
    }

    // ---- Icons ----------------------------------------------------------------
    component DockIcon: Item {
        id: slot
        required property int slotIndex
        property var source
        property bool running: false
        property bool bouncing: false
        readonly property bool lifted: dock.dragIndex === slotIndex
        // macOS darkens an icon while it's held down.
        readonly property bool held: pointer.pressed && pointer.pressIndex === slotIndex && !lifted
        x: lifted ? dock.dragPoint.x - width / 2 : (dock.layout.x[slotIndex] ?? 0)
        width: dock.layout.w[slotIndex] ?? dock.iconSize
        y: (lifted ? Math.min(dock.iconBottom, dock.dragPoint.y + width / 2) : dock.iconBottom) - width - bounce
        height: width
        z: lifted ? 10 : 0
        opacity: lifted && dock.dragRemoves && !slot.running ? 0.6 : 1
        // App icons that don't fill the squircle sit on macOS 26's grey tile.
        // Objects such as the Trash keep their own shape on the theme's grid.
        property bool appIcon: true
        readonly property real bodyScale: !appIcon ? 1024 / 896
            : art.source ? (host.iconRevision, host.squircleScale(art.source)) : 1
        readonly property bool tiled: bodyScale <= 0
        // The macOS launch bounce.
        property real bounce: 0
        SequentialAnimation on bounce {
            running: slot.bouncing
            loops: Animation.Infinite
            alwaysRunToEnd: true
            NumberAnimation { to: dock.iconSize * 0.5; duration: 300; easing.type: Easing.OutQuad }
            NumberAnimation { to: 0; duration: 300; easing.type: Easing.InQuad }
            PauseAnimation { duration: 80 }
        }
        Rectangle {
            visible: slot.tiled
            anchors.fill: parent
            layer.enabled: slot.held
            layer.effect: MultiEffect { brightness: -0.35 }
            radius: width * 0.225
            gradient: Gradient {
                GradientStop { position: 0; color: "#f4f4f6" }
                GradientStop { position: 1; color: "#d6d6db" }
            }
            border.width: 0.5
            border.color: Qt.rgba(0, 0, 0, 0.12)
        }
        Kirigami.Icon {
            id: art
            source: slot.source
            layer.enabled: slot.held
            layer.effect: MultiEffect { brightness: -0.35 }
            // A new icon theme: let go of the old picture, then draw the
            // same icon again, now from the new theme.
            Connections {
                target: host
                function onIconThemeChanged() {
                    art.source = "";
                    art.source = Qt.binding(() => slot.source);
                }
            }
            anchors.centerIn: parent
            width: (slot.tiled ? parent.width * 0.78 : parent.width * slot.bodyScale) + dock.iconNudge
            height: width
            smooth: true
            roundToIconSize: false
        }
        Rectangle {
            visible: slot.running && !slot.lifted
            width: 4; height: 4; radius: 2
            anchors.horizontalCenter: parent.horizontalCenter
            y: dock.glassTop + dock.dockHeight - 7 - slot.y
            color: ink.text
            opacity: 0.75
        }
    }

    Repeater {
        id: taskRepeater
        model: tasksModel
        delegate: DockIcon {
            required property int index
            required property var model
            readonly property bool isWindow: model.IsWindow === true
            readonly property bool isActive: model.IsActive === true
            readonly property bool isGroup: (model.ChildCount ?? 0) > 1
            // The app's name, like macOS (display is a window's title).
            readonly property string label: model.AppName || model.display || ""
            readonly property var launcherUrl: model.LauncherUrlWithoutIcon
            readonly property string appId: model.AppId ?? ""
            readonly property bool isMinimized: model.IsMinimized === true
            readonly property bool isMaximized: model.IsMaximized === true
            readonly property bool isFullScreen: model.IsFullScreen === true
            readonly property bool isKeepAbove: model.IsKeepAbove === true
            readonly property bool isKeepBelow: model.IsKeepBelow === true
            slotIndex: index
            source: model.decoration
            // Pantry is always running (it is the desktop), like macOS.
            readonly property bool isPantry: /^preferred:\/\/filemanager|org\.mangoos\.Pantry/.test(String(launcherUrl))
            // Launchpad opens over the desktop, it isn't an app starting: macOS never bounces it.
            readonly property bool isLaunchpad: /org\.mangoos\.Launchpad|mac-tahoe-liquid-kde\.apps\.desktop/.test(String(launcherUrl))
            running: (isWindow || isPantry) && dock.indicators
            readonly property string launchKey: String(launcherUrl || appId)
            // Pantry is already running, so opening it isn't a launch: no bounce
            // (it still bounces when it asks for attention, as Finder does).
            bouncing: !isLaunchpad && (model.IsDemandingAttention === true
                      || (!isPantry && ((model.IsStartup === true && dock.animateLaunch)
                                        || dock.launching[launchKey] !== undefined)))
            // The window is up: this bounce ends (once it lands).
            onIsWindowChanged: if (isWindow) dock.setLaunching(launchKey, false)
        }
    }

    // The divider: a hairline, and the handle that resizes the Dock.
    Rectangle {
        x: (dock.layout.x[dock.separatorIndex] ?? 0) + (dock.layout.w[dock.separatorIndex] ?? 0) / 2
        width: 1
        height: Math.round(dock.dockHeight * 0.62)
        y: dock.glassTop + (dock.dockHeight - height) / 2
        color: ink.text
        opacity: 0.25
    }

    DockIcon {
        slotIndex: dock.downloadsIndex
        appIcon: false
        source: "folder-downloads"
        visible: !stack.open && (dock.stackDisplay === "folder" || dock.downloads.length === 0)
    }
    // While its stack is open, macOS shows a close button in the icon's place.
    Rectangle {
        visible: stack.open
        readonly property real size: (dock.layout.w[dock.downloadsIndex] ?? dock.iconSize) * 0.86
        x: (dock.layout.x[dock.downloadsIndex] ?? 0) + ((dock.layout.w[dock.downloadsIndex] ?? dock.iconSize) - size) / 2
        y: dock.iconBottom - (dock.layout.w[dock.downloadsIndex] ?? dock.iconSize) + ((dock.layout.w[dock.downloadsIndex] ?? dock.iconSize) - size) / 2
        width: size
        height: size
        radius: size * 0.225
        color: ink.panel(0.85)
        border.color: ink.wash(0.12)
        Kirigami.Icon {
            anchors.centerIn: parent
            width: parent.size * 0.42
            height: width
            source: "go-down-symbolic"
            isMask: true
            color: ink.text
        }
    }
    // "Display as Stack": the newest files piled up, slightly turned; the
    // newest sits on top.
    Item {
        id: stackIcon
        visible: !stack.open && dock.stackDisplay !== "folder" && dock.downloads.length > 0
        x: dock.layout.x[dock.downloadsIndex] ?? 0
        width: dock.layout.w[dock.downloadsIndex] ?? dock.iconSize
        height: width
        y: dock.iconBottom - width
        readonly property int pile: Math.min(3, dock.downloads.length)
        Repeater {
            model: stackIcon.pile
            delegate: Item {
                required property int index
                // Drawn bottom-up: the oldest of the pile first.
                readonly property var entry: dock.downloads[stackIcon.pile - 1 - index]
                anchors.centerIn: parent
                anchors.verticalCenterOffset: -index * parent.width * 0.04
                width: parent.width * 0.86
                height: width
                rotation: stackIcon.pile - 1 - index === 0 ? 0 : (index % 2 ? 6 : -7)
                FileThumb { anchors.fill: parent; entry: parent.entry }
            }
        }
    }

    component FileThumb: Item {
        property var entry: ({})
        Image {
            id: picture
            anchors.fill: parent
            visible: !!parent.entry.image && status === Image.Ready
            source: parent.entry.image ? parent.entry.url : ""
            sourceSize: Qt.size(160, 160)
            asynchronous: true
            fillMode: Image.PreserveAspectFit
            smooth: true
        }
        Kirigami.Icon {
            anchors.fill: parent
            visible: !picture.visible
            source: parent.entry.icon || "text-x-generic"
        }
    }

    // Minimized windows: a live thumbnail with the app's badge, like macOS.
    Repeater {
        id: windowRepeater
        model: windowsModel
        delegate: Item {
            id: win
            required property var model
            required property int index
            readonly property string wid: (model.WinIdList && model.WinIdList.length > 0) ? String(model.WinIdList[0]) : ""
            readonly property bool minimized: model.IsWindow === true && model.IsMinimized === true
            readonly property int order: dock.minimizedOrder.indexOf(wid)
            readonly property int slotIndex: dock.minimizedStart + order
            readonly property string label: model.display ?? ""
            readonly property var icon: model.decoration
            onMinimizedChanged: {
                landed = false;
                if (minimized) landTimer.restart();
                dock.updateMinimized(wid, minimized);
            }
            Component.onCompleted: { landed = minimized; dock.updateMinimized(wid, minimized); }
            Component.onDestruction: dock.updateMinimized(wid, false)
            visible: order >= 0
            // Plasma takes a window's minimize target from this item's own
            // place, so a window that isn't minimized yet waits (unseen) where
            // its slot will open: beside the Trash, half a slot to the left.
            readonly property real pendingX: (dock.layout.base[dock.trashIndex] ?? (dock.width / 2)) - (dock.iconSize + dock.gap) / 2 - dock.iconSize / 2
            x: order >= 0 ? (dock.layout.x[slotIndex] ?? 0) : pendingX
            width: order >= 0 ? (dock.layout.w[slotIndex] ?? dock.iconSize) : dock.iconSize
            height: width
            y: dock.iconBottom - width
            // The preview appears as the window lands, not before.
            // The poured window becomes the thumbnail as the Genie ends.
            readonly property real openness: dock.slotFactor[wid] ?? 1
            property bool landed: false
            // The preview fades in over the Genie's last moments, exactly where
            // the window lands, so the window turns into its thumbnail.
            Timer { id: landTimer; interval: Math.max(0, dock.genieDuration - 70); onTriggered: win.landed = true }
            opacity: landed && minimized ? 1 : 0
            Behavior on opacity { NumberAnimation { duration: 90 } }
            // The thumbnail's rectangle: the window's own shape, fitted in the
            // slot. The Genie aims at exactly this rectangle.
            readonly property real aspect: {
                const g = model.Geometry;
                return g && g.width > 0 && g.height > 0 ? g.width / g.height : 1.6;
            }
            Item {
                id: frame
                readonly property real inner: win.width * 0.88
                width: win.aspect >= 1 ? inner : inner * win.aspect
                height: win.aspect >= 1 ? inner / win.aspect : inner
                x: (win.width - width) / 2
                y: (win.height - height) / 2
            }
            function publish() {
                if (!wid || (order >= 0 && openness < 0.999)) return;
                // Not minimized yet: aim where its slot will be. The new slot
                // takes the Trash's place and the Dock, centred, grows by one
                // slot - so everything shifts left by half a slot.
                const v = dock.iconSize;
                const c = order >= 0 ? (dock.layout.base[slotIndex] ?? (dock.width / 2))
                    : (dock.layout.base[dock.trashIndex] ?? (dock.width / 2)) - (v + dock.gap) / 2;
                // Plasma places the target at the delegate item given (frame:
                // the thumbnail's rectangle) and takes its size from the rect.
                const inner = v * 0.88;
                const fw = win.aspect >= 1 ? inner : inner * win.aspect, fh = win.aspect >= 1 ? inner / win.aspect : inner;
                const p = dock.toGlobal(c - fw / 2, dock.height - dock.bottomGap - (dock.dockHeight + fh) / 2);
                windowsModel.requestPublishDelegateGeometry(windowsModel.makeModelIndex(index),
                    Qt.rect(p.x, p.y, fw, fh), frame);
            }
            Rectangle {
                x: frame.x; y: frame.y
                width: frame.width; height: frame.height
                radius: 4
                color: Qt.rgba(0, 0, 0, 0.25)
                Loader {
                    id: thumb
                    anchors.fill: parent
                    active: win.minimized && win.wid !== ""
                    sourceComponent: PipeWire.PipeWireSourceItem {
                        nodeId: request.nodeId
                        TaskManager.ScreencastingRequest { id: request; uuid: win.wid }
                    }
                }
                Kirigami.Icon {
                    anchors.centerIn: parent
                    width: parent.height * 0.6
                    height: width
                    source: win.icon
                    visible: !(thumb.item && thumb.item.ready)
                }
            }
            Kirigami.Icon {
                anchors.right: parent.right
                anchors.bottom: parent.bottom
                width: Math.round(parent.height * 0.4)
                height: width
                source: win.icon
                visible: thumb.item && thumb.item.ready
            }
        }
    }

    DockIcon {
        slotIndex: dock.trashIndex
        appIcon: false
        source: host.trashFull ? "user-trash-full" : "user-trash"
    }

    // ---- Name label above the hovered icon ------------------------------------
    function labelFor(i) {
        switch (kindAt(i)) {
        case "task": return taskRepeater.itemAt(i)?.label ?? "";
        case "downloads": return qsTr("Downloads");
        case "trash": return qsTr("Trash");
        case "minimized": return windowItem(minimizedOrder[i - minimizedStart])?.label ?? "";
        }
        return "";
    }
    Rectangle {
        id: nameLabel
        readonly property int target: dock.hoveredIndex
        readonly property string current: target >= 0 ? dock.labelFor(target) : ""
        // While fading out, keep the last name and place (otherwise it shrinks
        // to an empty dot at the window's corner, the screen's left edge).
        property string text: ""
        onCurrentChanged: if (current !== "") text = current
        property real lastX: 0
        property real lastY: 0
        Binding on lastX { when: nameLabel.target >= 0; value: dock.layout.x[nameLabel.target] + dock.layout.w[nameLabel.target] / 2 - nameLabel.width / 2; restoreMode: Binding.RestoreNone }
        Binding on lastY { when: nameLabel.target >= 0; value: dock.iconBottom - dock.layout.w[nameLabel.target] - nameLabel.height - 10; restoreMode: Binding.RestoreNone }
        visible: opacity > 0
        opacity: current !== "" ? 1 : 0
        Behavior on opacity { NumberAnimation { duration: 120 } }
        width: Math.min(labelText.implicitWidth + 24, 360)
        height: labelText.implicitHeight + 10
        radius: height / 2
        x: lastX
        y: lastY
        color: ink.panel(0.82)
        border.color: ink.wash(0.12)
        Text {
            id: labelText
            anchors.centerIn: parent
            width: Math.min(implicitWidth, 336)
            elide: Text.ElideRight
            text: nameLabel.text
            color: ink.text
            font.pixelSize: 13
        }
    }

    // ---- Removing an app: "Remove" while dragged out, then a poof --------------
    Rectangle {
        visible: dock.dragRemoves
        width: removeText.implicitWidth + 24
        height: removeText.implicitHeight + 10
        radius: height / 2
        x: dock.dragPoint.x - width / 2
        y: dock.dragPoint.y - dock.iconSize / 2 - height - 14
        z: 11
        color: ink.panel(0.82)
        border.color: ink.wash(0.12)
        Text {
            id: removeText
            anchors.centerIn: parent
            text: qsTr("Remove")
            color: ink.text
            font.pixelSize: 13
        }
    }
    Item {
        id: puff
        z: 12
        property real progress: 1
        visible: progress < 1
        function play(px, py) { x = px; y = py; puffAnimation.restart(); }
        NumberAnimation on progress { id: puffAnimation; running: false; from: 0; to: 1; duration: 480; easing.type: Easing.OutCubic }
        // A soft cloud: puffs that swell outwards and thin away.
        Repeater {
            model: 9
            delegate: Rectangle {
                required property int index
                readonly property real angle: index * 2 * Math.PI / 9 + 0.35
                readonly property real reach: dock.iconSize * (0.08 + 0.5 * puff.progress) * (index % 2 ? 0.8 : 1)
                readonly property real size: dock.iconSize * (0.32 + 0.42 * puff.progress) * (index % 3 === 0 ? 1.15 : 0.9)
                width: size; height: size; radius: size / 2
                x: Math.cos(angle) * reach - size / 2
                y: Math.sin(angle) * reach * 0.8 - size / 2
                color: "#f2f2f4"
                opacity: (1 - puff.progress) * 0.85
            }
        }
    }

    // ---- The Downloads stack: Fan, Grid or List ------------------------------
    Item {
        id: stack
        property bool open: false
        function close() {
            open = false;
            const overDock = pointer.containsMouse && pointer.mouseY >= dock.glassTop - 4;
            if (!overDock) dock.strength = 0;
        }
        anchors.fill: parent
        // macOS (the Fan, frame by frame): every file starts on the icon and
        // the column stretches up out of it, all together, easing out with
        // no bounce, in about a quarter second; the names fade in at the
        // end. Closing runs it back faster, names first.
        property real reveal: open ? 1 : 0
        Behavior on reveal {
            NumberAnimation { duration: stack.open ? 260 : 170; easing.type: stack.open ? Easing.OutCubic : Easing.InQuad }
        }
        visible: open || reveal > 0
        z: 18
        readonly property real labelReveal: Math.max(0, Math.min(1, (reveal - 0.55) / 0.45))
        readonly property int count: dock.downloads.length
        readonly property string mode: dock.stackView === "auto" ? (count <= 9 ? "fan" : "grid") : dock.stackView
        readonly property real anchorX: (dock.layout.x[dock.downloadsIndex] ?? 0) + (dock.layout.w[dock.downloadsIndex] ?? 0) / 2
        readonly property real anchorTop: dock.iconBottom - (dock.layout.w[dock.downloadsIndex] ?? dock.iconSize)
        readonly property rect panelRect: mode === "fan" ? Qt.rect(fan.x, fan.y, fan.width, fan.height)
            : Qt.rect(panel.x, panel.y, panel.width, panel.height)
        function openItem(entry) { close(); host.openUrl(entry.url); }

        // Fan: files rise from the icon in a gentle curve, names on the left.
        Item {
            id: fan
            visible: stack.mode === "fan"
            readonly property int shown: Math.min(stack.count, 10)
            readonly property real row: 58
            width: 340
            height: (shown + 1) * row + 10
            x: stack.anchorX - width + 60
            y: stack.anchorTop - height - 6
            Repeater {
                model: stack.visible && stack.mode === "fan" ? fan.shown : 0
                delegate: Item {
                    id: fanItem
                    required property int index
                    readonly property var entry: dock.downloads[index]
                    // macOS's fan bends right as it rises.
                    readonly property real bend: index * index * 1.6
                    readonly property real progress: stack.reveal
                    width: fan.width
                    height: fan.row
                    y: fan.height - (index + 1) * fan.row
                    // Rises out of the Downloads icon.
                    opacity: Math.min(1, progress * 4)
                    transform: Translate {
                        x: (1 - fanItem.progress) * (stack.anchorX - fan.x - (fan.width - 60 + fanItem.bend))
                        y: (1 - fanItem.progress) * (fan.height - fanItem.y + 4)
                    }
                    FileThumb {
                        id: fanThumb
                        entry: fanItem.entry
                        width: 48; height: 48
                        x: fan.width - 84 + fanItem.bend
                        anchors.verticalCenter: parent.verticalCenter
                    }
                    Rectangle {
                        opacity: stack.labelReveal
                        anchors.right: fanThumb.left
                        anchors.rightMargin: 10
                        anchors.verticalCenter: parent.verticalCenter
                        width: Math.min(fanName.implicitWidth + 20, 220)
                        height: fanName.implicitHeight + 8
                        radius: height / 2
                        color: fanMouse.containsMouse ? Kirigami.Theme.highlightColor : ink.panel(0.85)
                        Text {
                            id: fanName
                            anchors.centerIn: parent
                            width: Math.min(implicitWidth, 200)
                            elide: Text.ElideMiddle
                            text: fanItem.entry.name
                            color: fanMouse.containsMouse ? "white" : ink.text
                            font.pixelSize: 12
                        }
                    }
                    MouseArea {
                        id: fanMouse
                        anchors.fill: parent
                        hoverEnabled: true
                        acceptedButtons: Qt.LeftButton | Qt.RightButton
                        onClicked: mouse => {
                            if (mouse.button === Qt.RightButton)
                                dock.openFileMenu(fanItem.entry, Qt.point(fan.x + fanThumb.x + fanThumb.width / 2, fan.y + fanItem.y));
                            else stack.openItem(fanItem.entry);
                        }
                    }
                }
            }
            // The arrow at the top opens the folder, with how many files the
            // fan leaves out ("12 More in Pantry"), as macOS does.
            Rectangle {
                id: fanOpen
                readonly property real progress: stack.reveal
                width: 34; height: 34; radius: 17
                // Sits just above the top file, following the fan's curve.
                x: fan.width - 77 + fan.shown * fan.shown * 1.6
                y: fan.height - (fan.shown + 1) * fan.row + (fan.row - height) / 2
                opacity: Math.min(1, progress * 4)
                transform: Translate {
                    x: (1 - fanOpen.progress) * (stack.anchorX - fan.x - fanOpen.x - 17)
                    y: (1 - fanOpen.progress) * (fan.height - fanOpen.y)
                }
                color: openMouse.containsMouse ? Kirigami.Theme.highlightColor : ink.panel(0.85)
                Rectangle {
                    opacity: stack.labelReveal
                    anchors.right: parent.left
                    anchors.rightMargin: 10
                    anchors.verticalCenter: parent.verticalCenter
                    width: moreText.implicitWidth + 20
                    height: moreText.implicitHeight + 8
                    radius: height / 2
                    color: openMouse.containsMouse ? Kirigami.Theme.highlightColor : ink.panel(0.85)
                    Text {
                        id: moreText
                        anchors.centerIn: parent
                        text: stack.count > fan.shown ? qsTr("%1 More in Pantry").arg(stack.count - fan.shown) : qsTr("Open in Pantry")
                        color: openMouse.containsMouse ? "white" : ink.text
                        font.pixelSize: 12
                    }
                }
                Kirigami.Icon { anchors.centerIn: parent; width: 16; height: 16; source: "go-next-symbolic"; isMask: true; color: openMouse.containsMouse ? "white" : ink.text }
                MouseArea {
                    id: openMouse
                    // The name pill opens the folder too.
                    anchors.fill: parent
                    anchors.leftMargin: -(moreText.implicitWidth + 30)
                    hoverEnabled: true
                    onClicked: { stack.close(); host.openUrl(host.downloadsUrl); }
                }
            }
        }

        // Grid and List: a glass panel with the folder's name and Open in Pantry.
        Item {
            id: panel
            visible: stack.mode !== "fan"
            readonly property bool grid: stack.mode === "grid"
            readonly property int columns: Math.max(3, Math.min(5, Math.ceil(Math.sqrt(stack.count))))
            readonly property real cell: 100
            readonly property real contentHeight: grid ? Math.ceil(stack.count / columns) * 108 : stack.count * 30
            width: grid ? columns * cell + 24 : 300
            height: 44 + Math.max(30, Math.min(contentHeight, grid ? 108 * 3.5 : 30 * 10)) + 44
            x: Math.max(8, Math.min(dock.width - width - 8, stack.anchorX - width / 2))
            y: stack.anchorTop - height - 18
            // Grows out of the Downloads icon.
            readonly property real progress: stack.reveal
            opacity: Math.min(1, progress * 1.5)
            transform: Scale {
                origin.x: stack.anchorX - panel.x
                origin.y: panel.height + 18
                xScale: 0.7 + 0.3 * panel.progress
                yScale: 0.7 + 0.3 * panel.progress
            }
            Rectangle {
                anchors.fill: parent
                radius: 18
                color: ink.panel(0.72)
                border.color: ink.wash(0.1)
            }
            Text {
                x: 16; y: 14
                text: qsTr("Downloads")
                color: ink.text
                font.pixelSize: 15
                font.weight: Font.DemiBold
            }
            Flickable {
                id: panelScroll
                x: 12; y: 44
                width: parent.width - 24
                height: parent.height - 88
                clip: true
                contentHeight: panel.contentHeight
                boundsBehavior: Flickable.StopAtBounds
                Flow {
                    width: panelScroll.width
                    Repeater {
                        model: stack.visible && stack.mode !== "fan" ? dock.downloads : []
                        delegate: Item {
                            id: cellItem
                            required property var modelData
                            width: panel.grid ? panel.cell : panelScroll.width
                            height: panel.grid ? 108 : 30
                            Rectangle {
                                anchors.fill: parent
                                anchors.margins: 2
                                radius: 8
                                color: cellMouse.containsMouse ? (panel.grid ? ink.wash(0.12) : Kirigami.Theme.highlightColor) : "transparent"
                            }
                            FileThumb {
                                entry: cellItem.modelData
                                width: panel.grid ? 60 : 20
                                height: width
                                x: panel.grid ? (parent.width - width) / 2 : 8
                                y: panel.grid ? 8 : 5
                            }
                            Text {
                                x: panel.grid ? 4 : 36
                                y: panel.grid ? 72 : 7
                                width: panel.grid ? parent.width - 8 : parent.width - 44
                                horizontalAlignment: panel.grid ? Text.AlignHCenter : Text.AlignLeft
                                text: cellItem.modelData.name
                                elide: Text.ElideMiddle
                                maximumLineCount: panel.grid ? 2 : 1
                                wrapMode: panel.grid ? Text.WrapAnywhere : Text.NoWrap
                                color: cellMouse.containsMouse && !panel.grid ? "white" : ink.text
                                font.pixelSize: panel.grid ? 11 : 13
                            }
                            MouseArea {
                                id: cellMouse
                                anchors.fill: parent
                                hoverEnabled: true
                                acceptedButtons: Qt.LeftButton | Qt.RightButton
                                onClicked: mouse => {
                                    if (mouse.button === Qt.RightButton) {
                                        const p = cellItem.mapToItem(stack, cellItem.width / 2, 0);
                                        dock.openFileMenu(cellItem.modelData, Qt.point(p.x, p.y));
                                    } else stack.openItem(cellItem.modelData);
                                }
                            }
                        }
                    }
                }
            }
            Rectangle {
                anchors.horizontalCenter: parent.horizontalCenter
                anchors.bottom: parent.bottom
                anchors.bottomMargin: 10
                width: pantryText.implicitWidth + 28
                height: 26
                radius: 13
                color: pantryMouse.containsMouse ? Kirigami.Theme.highlightColor : ink.wash(0.1)
                Text {
                    id: pantryText
                    anchors.centerIn: parent
                    text: qsTr("Open in Pantry")
                    color: pantryMouse.containsMouse ? "white" : ink.text
                    font.pixelSize: 13
                }
                MouseArea {
                    id: pantryMouse
                    anchors.fill: parent
                    hoverEnabled: true
                    onClicked: { stack.close(); host.openUrl(host.downloadsUrl); }
                }
            }
        }
    }


    // ---- Menus -----------------------------------------------------------------
    // macOS's Dock menu with Plasma's window controls: the app's windows, its
    // own actions, Options and More submenus, then Hide and Quit.
    function appEntries(url) {
        const list = [];
        for (const a of host.appActions(url))
            list.push({ text: a.text, icon: a.icon, action: () => host.runAppAction(url, a.index) });
        return list;
    }
    function desktopEntries(index) {
        const list = [{ text: qsTr("All Desktops"), action: () => tasksModel.requestVirtualDesktops(index, []) },
                      { separator: true }];
        const ids = desktopInfo.desktopIds, names = desktopInfo.desktopNames;
        for (let d = 0; d < ids.length; ++d)
            list.push({ text: names[d] || qsTr("Desktop %1").arg(d + 1),
                        action: () => tasksModel.requestVirtualDesktops(index, [ids[d]]) });
        list.push({ separator: true });
        list.push({ text: qsTr("New Desktop"), action: () => tasksModel.requestNewVirtualDesktop(index) });
        return list;
    }
    function openMenu(i) {
        const kind = kindAt(i);
        const entries = [];
        if (kind === "task") {
            const item = taskRepeater.itemAt(i);
            const index = tasksModel.makeModelIndex(i);
            const url = item.launcherUrl ? String(item.launcherUrl) : "";
            if (item.isWindow) {
                const count = Math.max(1, tasksModel.rowCount(index));
                // Firefox's tab counts come from its session file.
                const firefox = /firefox/i.test(url) || /firefox/i.test(item.appId) ? host.firefoxWindows() : [];
                for (let j = 0; j < Math.min(count, 8); ++j) {
                    const child = item.isGroup ? tasksModel.makeModelIndex(i, j) : index;
                    const title = String(tasksModel.data(child, Qt.DisplayRole) ?? "");
                    const match = firefox.find(w => w.title && title.startsWith(w.title));
                    entries.push({ text: title.replace(/ [\u2014\u2013-] Mozilla Firefox$/, ""),
                                   detail: match ? (match.tabs === 1 ? qsTr("1 tab") : qsTr("%1 tabs").arg(match.tabs)) : "",
                                   action: () => tasksModel.requestActivate(child) });
                }
                entries.push({ separator: true });
            }
            const actions = url ? appEntries(url) : [];
            if (actions.length) { entries.push(...actions); entries.push({ separator: true }); }
            const options = [];
            if (url && !dock.isRequired(url)) {
                const pinned = tasksModel.launcherPosition(url) >= 0;
                options.push({ text: qsTr("Keep in Dock"), checked: pinned, action: () => {
                    if (pinned) tasksModel.requestRemoveLauncher(url); else tasksModel.requestAddLauncher(url);
                    dock.saveLaunchers();
                } });
                const atLogin = host.opensAtLogin(url);
                options.push({ text: qsTr("Open at Login"), checked: atLogin, action: () => host.setOpensAtLogin(url, !atLogin) });
            }
            if (item.isWindow) {
                options.push({ separator: true });
                options.push({ text: qsTr("Assign To"), submenuTitle: true, disabled: true });
                options.push(...desktopEntries(index));
            }
            if (options.length) entries.push({ text: qsTr("Options"), submenu: options });
            if (item.isWindow) {
                entries.push({ text: qsTr("Show All Windows"), action: () => {
                    tasksModel.requestActivate(index);
                    showAllTimer.restart();
                } });
                if (!actions.length)
                    entries.push({ text: qsTr("New Window"), action: () => tasksModel.requestNewInstance(index) });
                entries.push({ text: qsTr("More"), submenu: [
                    { text: qsTr("Minimize"), checked: item.isMinimized, action: () => tasksModel.requestToggleMinimized(index) },
                    { text: qsTr("Maximize"), checked: item.isMaximized, action: () => tasksModel.requestToggleMaximized(index) },
                    { text: qsTr("Full Screen"), checked: item.isFullScreen, action: () => tasksModel.requestToggleFullScreen(index) },
                    { text: qsTr("Keep Above Others"), checked: item.isKeepAbove, action: () => tasksModel.requestToggleKeepAbove(index) },
                    { text: qsTr("Keep Below Others"), checked: item.isKeepBelow, action: () => tasksModel.requestToggleKeepBelow(index) },
                    { separator: true },
                    { text: qsTr("Move"), action: () => { tasksModel.requestActivate(index); tasksModel.requestMove(index); } },
                    { text: qsTr("Resize"), action: () => { tasksModel.requestActivate(index); tasksModel.requestResize(index); } },
                ] });
                entries.push({ separator: true });
                entries.push({ text: qsTr("Hide"), action: () => tasksModel.requestToggleMinimized(index) });
                entries.push({ text: item.isGroup ? qsTr("Quit All Windows") : qsTr("Quit"), action: () => tasksModel.requestClose(index) });
            } else {
                entries.push({ separator: true });
                entries.push({ text: qsTr("Open"), action: () => tasksModel.requestActivate(index) });
            }
        } else if (kind === "trash") {
            entries.push({ text: qsTr("Open"), action: () => host.openUrl("trash:/") });
            if (host.trashFull)
                entries.push({ text: qsTr("Empty Trash…"), action: () => Qt.callLater(() => dock.confirmEmptyTrash(i)) });
        } else if (kind === "downloads") {
            const pick = (key, value, current, text) => ({ text: text, checked: current === value,
                                                           action: () => dock.setStack(key, value) });
            entries.push({ text: qsTr("Sort by"), submenuTitle: true, disabled: true });
            entries.push(pick("StackSort", "name", stackSort, qsTr("Name")));
            entries.push(pick("StackSort", "added", stackSort, qsTr("Date Added")));
            entries.push(pick("StackSort", "modified", stackSort, qsTr("Date Modified")));
            entries.push(pick("StackSort", "created", stackSort, qsTr("Date Created")));
            entries.push(pick("StackSort", "kind", stackSort, qsTr("Kind")));
            entries.push({ separator: true });
            entries.push({ text: qsTr("Display as"), submenuTitle: true, disabled: true });
            entries.push(pick("StackDisplay", "folder", stackDisplay, qsTr("Folder")));
            entries.push(pick("StackDisplay", "stack", stackDisplay, qsTr("Stack")));
            entries.push({ separator: true });
            entries.push({ text: qsTr("View content as"), submenuTitle: true, disabled: true });
            entries.push(pick("StackView", "fan", stackView, qsTr("Fan")));
            entries.push(pick("StackView", "grid", stackView, qsTr("Grid")));
            entries.push(pick("StackView", "list", stackView, qsTr("List")));
            entries.push(pick("StackView", "auto", stackView, qsTr("Automatic")));
            entries.push({ separator: true });
            entries.push({ text: qsTr("Options"), submenu: [
                { text: qsTr("Show in Pantry"), action: () => host.showInFileManager(host.downloadsUrl) },
            ] });
            entries.push({ separator: true });
            entries.push({ text: qsTr("Open “Downloads”"), action: () => host.openUrl(host.downloadsUrl) });
        } else if (kind === "minimized") {
            const w = windowItem(minimizedOrder[i - minimizedStart]);
            if (!w) return;
            const index = windowsModel.makeModelIndex(w.index);
            entries.push({ text: qsTr("Open"), action: () => windowsModel.requestActivate(index) });
            entries.push({ separator: true });
            entries.push({ text: qsTr("Close"), action: () => windowsModel.requestClose(index) });
        }
        if (!entries.length) return;
        showMenu(entries, i);
    }
    function showMenu(entries, anchorIndex, point) {
        menu.subEntries = [];
        menu.entries = entries;
        menu.anchorIndex = anchorIndex;
        menu.anchorPoint = point ?? Qt.point(-1, -1);
        menu.open = true;
    }
    // A file in a stack: the Pantry-style menu, with icons.
    function openFileMenu(entry, point) {
        stack.open = false;
        showMenu([
            { text: qsTr("Open"), icon: "document-open", action: () => host.openUrl(entry.url) },
            { text: qsTr("Show in Pantry"), icon: "folder-open", action: () => host.showInFileManager(entry.url) },
            { separator: true },
            { text: qsTr("Move to Trash"), icon: "user-trash", action: () => host.moveToTrash([entry.url]) },
            { separator: true },
            { text: qsTr("Copy"), icon: "edit-copy", action: () => host.copyUrls([entry.url]) },
        ], downloadsIndex, point);
    }
    // KWin's "windows of the current app" view, once the app is active.
    Timer { id: showAllTimer; interval: 180; onTriggered: host.invokeKWinShortcut("ExposeClass") }

    // Like macOS, emptying the Trash asks first; it can't be undone.
    function confirmEmptyTrash(i) {
        showMenu([
            { text: qsTr("Erase all items in the Trash permanently?"), disabled: true },
            { separator: true },
            { text: qsTr("Empty Trash"), action: () => host.emptyTrash() },
            { text: qsTr("Cancel"), action: () => {} },
        ], i);
    }

    component MenuPanel: Item {
        id: panel
        property var entries: []
        // Hovering an entry with a submenu reports it here.
        signal submenuRequested(var entries, real y)
        // Sized from the widest entry's natural width.
        property real widest: 0
        onEntriesChanged: widest = 0
        width: Math.max(200, widest + 16)
        height: column.implicitHeight + 16
        z: 20
        // A dark tint over the menu's glass keeps the text readable.
        Rectangle {
            anchors.fill: parent
            radius: 18
            color: ink.panel(0.72)
            border.color: ink.wash(0.1)
        }
        Column {
            id: column
            x: 8; y: 8
            width: panel.width - 16
            Repeater {
                model: panel.entries
                delegate: Item {
                    id: entry
                    required property var modelData
                    width: column.width
                    implicitWidth: Math.min(entryText.implicitWidth, 260) + (modelData.submenu ? 64 : 52)
                        + (modelData.detail ? detailText.implicitWidth + 20 : 0)
                    onImplicitWidthChanged: panel.widest = Math.max(panel.widest, implicitWidth)
                    Component.onCompleted: panel.widest = Math.max(panel.widest, implicitWidth)
                    height: modelData.separator ? 11 : (modelData.submenuTitle ? 24 : 28)
                    readonly property bool active: !modelData.separator && !modelData.disabled
                    // Hovered (or its submenu open): the accent pill, white text.
                    readonly property bool hot: active && (entryMouse.containsMouse
                        || (!!modelData.submenu && menu.subEntries === modelData.submenu))
                    Rectangle {
                        visible: entry.modelData.separator === true
                        anchors.centerIn: parent
                        width: parent.width - 16
                        height: 1
                        color: ink.wash(0.14)
                    }
                    Rectangle {
                        visible: entry.active && (entryMouse.containsMouse
                            || (!!entry.modelData.submenu && menu.subEntries === entry.modelData.submenu))
                        anchors.fill: parent
                        radius: 9
                        color: Kirigami.Theme.highlightColor
                    }
                    Text {
                        visible: entry.modelData.checked === true
                        x: 8
                        anchors.verticalCenter: parent.verticalCenter
                        text: "✓"
                        color: entry.hot ? "white" : ink.text
                        font.pixelSize: 14
                    }
                    Kirigami.Icon {
                        visible: !!entry.modelData.icon && !entry.modelData.checked
                        x: 6
                        anchors.verticalCenter: parent.verticalCenter
                        width: 14; height: 14
                        source: entry.modelData.icon ?? ""
                        isMask: true
                        color: entry.hot ? "white" : ink.text
                    }
                    // Long titles fade out at the end, like macOS, instead of
                    // running on or ending in an ellipsis.
                    Item {
                        id: entryTextBox
                        visible: !entry.modelData.separator
                        x: 24
                        // Ends before the tab count or submenu arrow.
                        width: Math.max(0, Math.min(entryText.implicitWidth, 260,
                            entry.width - 24 - (entry.modelData.detail ? detailText.implicitWidth + 22
                                                : entry.modelData.submenu ? 28 : 10)))
                        height: entryText.implicitHeight
                        anchors.verticalCenter: parent.verticalCenter
                        clip: true
                        readonly property bool fades: entryText.implicitWidth > width
                        layer.enabled: fades
                        layer.effect: MultiEffect {
                            maskEnabled: true
                            maskSource: fadeMask
                        }
                        Text {
                            id: entryText
                            text: entry.modelData.text ?? ""
                            color: entry.hot ? "white" : ink.text
                            opacity: entry.modelData.submenuTitle ? 0.45 : (entry.modelData.disabled ? 0.55 : 1)
                            font.pixelSize: entry.modelData.submenuTitle ? 12 : 14
                            font.weight: entry.modelData.submenuTitle ? Font.DemiBold : Font.Normal
                        }
                    }
                    Item {
                        id: fadeMask
                        visible: false
                        width: entryTextBox.width
                        height: entryTextBox.height
                        layer.enabled: true
                        Rectangle {
                            anchors.fill: parent
                            gradient: Gradient {
                                orientation: Gradient.Horizontal
                                GradientStop { position: 0; color: "white" }
                                GradientStop { position: Math.max(0, 1 - 36 / Math.max(1, fadeMask.width)); color: "white" }
                                GradientStop { position: 1; color: "transparent" }
                            }
                        }
                    }
                    Text {
                        id: detailText
                        visible: !!entry.modelData.detail
                        anchors.right: parent.right
                        anchors.rightMargin: 10
                        anchors.verticalCenter: parent.verticalCenter
                        text: entry.modelData.detail ?? ""
                        color: entry.hot ? "white" : ink.text
                        opacity: 0.5
                        font.pixelSize: 13
                    }
                    Text {
                        visible: !!entry.modelData.submenu
                        anchors.right: parent.right
                        anchors.rightMargin: 8
                        anchors.verticalCenter: parent.verticalCenter
                        text: "›"
                        color: entry.hot ? "white" : ink.text
                        font.pixelSize: 15
                    }
                    MouseArea {
                        id: entryMouse
                        anchors.fill: parent
                        enabled: entry.active
                        hoverEnabled: true
                        onContainsMouseChanged: if (containsMouse) {
                            if (entry.modelData.submenu)
                                panel.submenuRequested(entry.modelData.submenu, panel.y + column.y + entry.y);
                            else if (panel === menuPanel)
                                menu.subEntries = [];
                        }
                        onClicked: {
                            if (entry.modelData.submenu) {
                                panel.submenuRequested(entry.modelData.submenu, panel.y + column.y + entry.y);
                                return;
                            }
                            const action = entry.modelData.action;
                            menu.close();
                            if (action) action();
                        }
                    }
                }
            }
        }
    }

    Item {
        id: menu
        property var entries: []
        property var subEntries: []
        property real subY: 0
        property bool open: false
        property int anchorIndex: -1
        // The (frozen) magnified icon the menu points at.
        property point anchorPoint: Qt.point(-1, -1)
        readonly property bool pointed: anchorPoint.x >= 0
        readonly property real anchorX: pointed ? anchorPoint.x
            : anchorIndex >= 0 ? dock.layout.x[anchorIndex] + dock.layout.w[anchorIndex] / 2 : 0
        readonly property real anchorTop: pointed ? anchorPoint.y
            : anchorIndex >= 0 ? dock.iconBottom - dock.layout.w[anchorIndex] : dock.glassTop
        function close() {
            open = false;
            subEntries = [];
            const overDock = pointer.containsMouse && pointer.mouseY >= dock.glassTop - 4
                && dock.indexAt(pointer.mouseX) >= 0;
            if (overDock) {
                dock.pointerX = pointer.mouseX;
            } else {
                dock.strength = 0;
                if (dock.autohide) hideTimer.restart();
            }
        }
        visible: open
        anchors.fill: parent
        z: 20
        readonly property rect mainRect: Qt.rect(menuPanel.x, menuPanel.y, menuPanel.width, menuPanel.height)
        readonly property rect subRect: Qt.rect(subPanel.x, subPanel.y, subPanel.width, subPanel.height)
        MenuPanel {
            id: menuPanel
            entries: menu.entries
            x: Math.max(8, Math.min(dock.width - width - 8, menu.anchorX - width / 2))
            y: Math.max(4, menu.anchorTop - height - 18)
            onSubmenuRequested: (list, y) => { menu.subEntries = list; menu.subY = y; }
        }
        // The tail pointing at the icon, as on macOS.
        Rectangle {
            width: 14; height: 14
            rotation: 45
            x: Math.max(menuPanel.x + 20, Math.min(menuPanel.x + menuPanel.width - 34, menu.anchorX - 7))
            y: menuPanel.y + menuPanel.height - 8
            color: ink.panel(0.92)
            border.color: ink.wash(0.1)
            z: 19
        }
        // Submenus open beside their entry, to the right unless there's no room.
        MenuPanel {
            id: subPanel
            visible: menu.subEntries.length > 0
            entries: menu.subEntries
            x: menuPanel.x + menuPanel.width + 4 + width < dock.width - 8
                ? menuPanel.x + menuPanel.width + 4 : menuPanel.x - width - 4
            y: Math.max(4, Math.min(menuPanel.y + menuPanel.height - height, menu.subY - 8))
        }
    }
}
