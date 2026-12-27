// SPDX-License-Identifier: GPL-3.0-or-later
// The desktop is Pantry's, as on macOS: disks and the Desktop folder's
// files, placed freely (remembered), or arranged by Sort By, Clean Up or
// Stacks. Selection box, drag and drop, menus, Quick Look, renaming and
// shortcuts as in a Pantry window. A layer above the wallpaper, below windows.
import QtQuick
import QtQuick.Controls as QQC2
import QtQuick.Window
import org.kde.layershell as LayerShell
import org.kde.kirigami as Kirigami
import org.mangoos.pantry
import org.kde.mac.tahoe.launcher as Native

Window {
    id: desk
    color: "transparent"
    visible: true
    width: Screen.width
    height: Screen.height
    title: qsTr("Desktop")
    objectName: "pantryDesktop"   // PantryMenu: KWin's glass behind menus here

    // KWin treats "dock" layers as shell surfaces (no frame blur).
    LayerShell.Window.scope: "dock"
    LayerShell.Window.layer: LayerShell.Window.LayerBottom
    LayerShell.Window.anchors: LayerShell.Window.AnchorTop | LayerShell.Window.AnchorBottom
        | LayerShell.Window.AnchorLeft | LayerShell.Window.AnchorRight
    LayerShell.Window.exclusionZone: 0          // stay clear of the menu bar and Dock
    LayerShell.Window.keyboardInteractivity: LayerShell.Window.KeyboardInteractivityOnDemand

    // Right-click menus: the glass of About This Computer behind them.
    Native.GlassSettings { component: "about"; window: desk }
    Native.ControlGlass {
        window: desk
        // Clickable: the menus and the desktop, but not Plasma's widgets on it.
        maskWindow: true
        surfaces: MenuGlass.surfaces(desk).concat(host.desktopInputSurfaces.length ? host.desktopInputSurfaces
            : [{ x: 0, y: 0, width: desk.width, height: desk.height, glass: false }])
    }

    // ---- View Options --------------------------------------------------------------------
    function opt(key, fallback) { return host.setting(key, fallback); }
    property int iconSize: opt("DesktopIconSize", 84)
    property int gridSpacing: opt("DesktopGridSpacing", 40)
    property int textSize: opt("DesktopTextSize", 13)
    property bool labelRight: opt("DesktopLabelPosition", "bottom") === "right"
    property bool itemInfo: opt("DesktopItemInfo", true)
    property bool iconPreview: opt("DesktopIconPreview", true)
    property string sortBy: opt("DesktopSortBy", "none")
    property bool useStacks: opt("DesktopStacks", false)
    property string stackGroup: opt("DesktopStackGroup", "kind")
    function readOptions() {
        iconSize = opt("DesktopIconSize", 84);
        gridSpacing = opt("DesktopGridSpacing", 40);
        textSize = opt("DesktopTextSize", 13);
        labelRight = opt("DesktopLabelPosition", "bottom") === "right";
        itemInfo = opt("DesktopItemInfo", true);
        iconPreview = opt("DesktopIconPreview", true);
        sortBy = opt("DesktopSortBy", "none");
        useStacks = opt("DesktopStacks", false);
        stackGroup = opt("DesktopStackGroup", "kind");
        desktopFolder.showExtensions = opt("ShowExtensions", false);
        refreshVolumes();
    }
    onIconSizeChanged: Qt.callLater(rebuild)
    onGridSpacingChanged: Qt.callLater(rebuild)
    onLabelRightChanged: Qt.callLater(rebuild)
    onSortByChanged: Qt.callLater(rebuild)
    onUseStacksChanged: Qt.callLater(rebuild)
    onStackGroupChanged: Qt.callLater(rebuild)

    // The icons fade in when Pantry starts and out when it quits, as on macOS.
    property real shown: 0
    Behavior on shown { NumberAnimation { id: fade; duration: 350; easing.type: Easing.InOutQuad } }
    Binding { target: desk.contentItem; property: "opacity"; value: desk.shown }
    function fadeOut(done) {
        shown = 0;
        fadeTimer.done = done;
        fadeTimer.start();
    }
    // Wait for the surface to be on screen, so the fade is seen.
    Timer { id: fadeInTimer; interval: 250; onTriggered: desk.shown = 1 }
    Timer {
        id: fadeTimer
        property var done
        interval: 380
        onTriggered: if (done) done()
    }

    Component.onCompleted: { fadeInTimer.start(); host.hidePlasmaDesktopIcons(); host.passDesktopWidgets(desk); positions = host.readJson("desktop-layout") || ({}); }

    // ---- Contents --------------------------------------------------------------------
    // MangoOS shows MangoOS HD on the desktop by default.
    readonly property var defaults: ({ harddisks: true, external: true, cds: true, servers: false })
    property var volumes: []
    function refreshVolumes() {
        volumes = places.volumes().filter(v => host.setting("Desktop_" + v.category, defaults[v.category]));
        Qt.callLater(rebuild);
    }
    Connections { target: places; function onSidebarChanged() { desk.refreshVolumes(); } }
    Connections {
        target: host
        function onSettingsChanged() { desk.readOptions(); }
        function onTagsChanged() { desktopFolder.tagsTouched(); Qt.callLater(desk.rebuild); }
    }
    readonly property url desktopUrl: "file://" + host.standardPath("desktop")
    FolderModel {
        id: desktopFolder
        url: desk.desktopUrl
        showExtensions: host.setting("ShowExtensions", false)
        Component.onCompleted: desk.refreshVolumes()
        onCountChanged: Qt.callLater(desk.rebuild)
        onDataChanged: Qt.callLater(desk.rebuild)
    }
    Selection { id: picks }
    property int volumeSelected: -1
    function selectedItems() { return picks.rows.map(r => desktopFolder.get(r)); }
    function selectedUrls() { return selectedItems().map(i => i.url); }
    function clearAll() { picks.clear(); volumeSelected = -1; }

    // ---- Layout -----------------------------------------------------------------------
    // Free placement (positions remembered by name), or arranged in columns
    // from the top-right when Sort By or Stacks is on.
    readonly property real cellWidth: labelRight ? iconSize + 150 + gridSpacing * 0.4 : Math.max(iconSize + 40, iconSize * 1.2 + 24) + gridSpacing * 0.5
    readonly property real cellHeight: labelRight ? iconSize + 14 + gridSpacing * 0.3 : iconSize + 58 + gridSpacing * 0.4
    readonly property real margin: 12
    readonly property int rows: Math.max(1, Math.floor((height - margin) / cellHeight))
    function slotX(slot) { return width - margin - (Math.floor(slot / rows) + 1) * cellWidth; }
    function slotY(slot) { return margin + (slot % rows) * cellHeight; }
    function slotOf(x, y) {
        const col = Math.max(0, Math.round((width - margin - cellWidth - x) / cellWidth));
        const row = Math.max(0, Math.min(rows - 1, Math.round((y - margin) / cellHeight)));
        return col * rows + row;
    }

    property var positions: ({})      // name -> [x, y]
    property var entries: []         // what is on the desktop, in order
    property var placed: []          // [x, y] per entry
    property string expandedStack: ""
    property var entryByKey: ({})
    property var spotByKey: ({})
    ListModel { id: keysModel }
    // Where a new icon starts: a stack's files fan out from the stack.
    function originFor(key) {
        if (expandedStack === "") return null;
        const stack = entryByKey["stack:" + expandedStack];
        if (stack && stack.members.some(m => m.key === key)) return spotByKey["stack:" + expandedStack];
        return null;
    }
    function savePositions() { host.writeJson("desktop-layout", positions); }

    function stackOf(item) {
        const now = Date.now(), day = 86400000;
        const dated = which => {
            const t = host.fileTime(item.url, which), age = now - t;
            if (age < day) return qsTr("Today");
            if (age < 2 * day) return qsTr("Yesterday");
            if (age < 7 * day) return qsTr("Previous 7 Days");
            if (age < 30 * day) return qsTr("Previous 30 Days");
            return Qt.formatDate(new Date(t), "MMMM yyyy");
        };
        switch (stackGroup) {
        case "opened": return dated("opened");
        case "added": return dated("added");
        case "modified": return dated("modified");
        case "created": return dated("created");
        case "tags": return item.tags && item.tags.length ? qsTr(item.tags[0]) : qsTr("No Tags");
        }
        const m = String(item.mimeType);
        if (/^image\//.test(m)) return /^Screen ?[Ss]hot/.test(item.name) ? qsTr("Screenshots") : qsTr("Images");
        if (/^video\//.test(m)) return qsTr("Movies");
        if (/^audio\//.test(m)) return qsTr("Music");
        if (/pdf/.test(m)) return qsTr("PDF Documents");
        if (/spreadsheet|excel|csv/.test(m)) return qsTr("Spreadsheets");
        if (/presentation|powerpoint/.test(m)) return qsTr("Presentations");
        if (/^text\/|document|msword|opendocument\.text|rtf/.test(m)) return qsTr("Documents");
        return qsTr("Other");
    }
    function compare(key) {
        const t = (i, w) => host.fileTime(i.url, w);
        switch (key) {
        case "kind": return (a, b) => String(a.kind).localeCompare(b.kind) || a.name.localeCompare(b.name);
        case "modified": return (a, b) => t(b, "modified") - t(a, "modified");
        case "added": return (a, b) => t(b, "added") - t(a, "added");
        case "created": return (a, b) => t(b, "created") - t(a, "created");
        case "opened": return (a, b) => t(b, "opened") - t(a, "opened");
        case "size": return (a, b) => (b.size || 0) - (a.size || 0);
        case "tags": return (a, b) => String((a.tags || [])[0] || "~").localeCompare(String((b.tags || [])[0] || "~"));
        }
        return (a, b) => a.name.localeCompare(b.name, undefined, { numeric: true });
    }

    function rebuild() {
        const list = volumes.map(v => ({ kind: "volume", key: "disk:" + v.name, volume: v }));
        const files = [];
        for (let r = 0; r < desktopFolder.count; ++r) {
            const item = desktopFolder.get(r);
            files.push({ kind: "file", key: item.fileName || item.name, row: r, item: item });
        }
        if (useStacks) {
            const groups = {};
            const folders = [];
            for (const f of files) {
                if (f.item.isDir) { folders.push(f); continue; }
                const g = stackOf(f.item);
                (groups[g] = groups[g] || []).push(f);
            }
            for (const title of Object.keys(groups).sort((a, b) => a.localeCompare(b))) {
                const members = groups[title].sort((a, b) => host.fileTime(b.item.url, "modified") - host.fileTime(a.item.url, "modified"));
                list.push({ kind: "stack", key: "stack:" + title, title: title, members: members });
                if (expandedStack === title) list.push(...members);
            }
            folders.sort((a, b) => compare("name")(a.item, b.item));
            list.push(...folders);
        } else if (sortBy !== "none") {
            const cmp = compare(sortBy);
            list.push(...files.sort((a, b) => cmp(a.item, b.item)));
        } else {
            list.push(...files);
        }
        // Arranged: slot order. Free: remembered spots, new items in free slots.
        const out = [];
        if (useStacks || sortBy !== "none") {
            for (let i = 0; i < list.length; ++i) out.push([slotX(i), slotY(i)]);
        } else {
            const taken = {};
            const fixed = list.map(e => positions[e.key]);
            fixed.forEach(p => { if (p) taken[slotOf(p[0], p[1])] = true; });
            let next = 0, changed = false;
            for (let i = 0; i < list.length; ++i) {
                let p = fixed[i];
                if (!p || p[0] > width - 20 || p[1] > height - 20) {
                    while (taken[next]) ++next;
                    taken[next] = true;
                    p = [slotX(next), slotY(next)];
                    positions[list[i].key] = p;
                    changed = true;
                }
                out.push(p);
            }
            if (changed) savePositions();
        }
        entries = list;
        placed = out;
        // Keyed delegates: an icon keeps its identity when the list changes,
        // so it glides to its new spot instead of being rebuilt.
        const byKey = {}, spots = {};
        list.forEach((e, i) => { byKey[e.key] = e; spots[e.key] = out[i]; });
        entryByKey = byKey;
        spotByKey = spots;
        for (let i = keysModel.count - 1; i >= 0; --i)
            if (!(keysModel.get(i).key in byKey)) keysModel.remove(i);
        const present = {};
        for (let i = 0; i < keysModel.count; ++i) present[keysModel.get(i).key] = true;
        for (const e of list) if (!present[e.key]) keysModel.append({ key: e.key });
    }

    // Move the selection by a drag's distance (free placement only).
    function moveSelection(dx, dy) {
        if (useStacks || sortBy !== "none") return;
        for (let i = 0; i < entries.length; ++i) {
            const e = entries[i];
            if (e.kind !== "file" || !picks.has(e.row)) continue;
            const p = placed[i];
            positions[e.key] = [Math.max(0, Math.min(width - cellWidth, p[0] + dx)), Math.max(0, Math.min(height - cellHeight, p[1] + dy))];
        }
        savePositions();
        rebuild();
    }
    // Clean Up: every icon to the nearest free grid spot; Clean Up By: in order.
    function cleanUp(key) {
        const order = entries.map((e, i) => ({ e: e, p: placed[i] }));
        if (key) {
            const cmp = compare(key);
            const volumesFirst = order.filter(o => o.e.kind === "volume");
            const rest = order.filter(o => o.e.kind === "file").sort((a, b) => cmp(a.e.item, b.e.item));
            [...volumesFirst, ...rest].forEach((o, i) => positions[o.e.key] = [slotX(i), slotY(i)]);
        } else {
            const taken = {};
            for (const o of order) {
                const home = slotOf(o.p[0], o.p[1]);
                let slot = home;
                for (let step = 1; taken[slot]; ++step) slot = home + step;
                taken[slot] = true;
                positions[o.e.key] = [slotX(slot), slotY(slot)];
            }
        }
        savePositions();
        rebuild();
    }
    function placeAt(name, x, y) {
        positions[name] = [Math.max(0, Math.min(width - cellWidth, x - cellWidth / 2)), Math.max(0, Math.min(height - cellHeight, y - iconSize / 2 - 6))];
        savePositions();
    }

    // ---- Background: drops, the selection box, the background menu -----------------------
    property bool internalDrag: false
    property point dragStart
    DropArea {
        anchors.fill: parent
        keys: ["text/uri-list"]
        onDropped: event => {
            if (desk.internalDrag) {
                // Moving icons around the desktop.
                desk.moveSelection(event.x - desk.dragStart.x, event.y - desk.dragStart.y);
                event.accept(Qt.IgnoreAction);
                return;
            }
            if (!event.hasUrls) return;
            // Files from elsewhere land where they're dropped.
            if (desk.sortBy === "none" && !desk.useStacks)
                event.urls.forEach((u, i) => desk.placeAt(decodeURIComponent(String(u).split("/").pop()), event.x + i * 14, event.y + i * 14));
            host.drop(event.urls, desk.desktopUrl, event.proposedAction === Qt.CopyAction);
            event.acceptProposedAction();
        }
    }
    property point menuPoint
    Item {
        id: surface
        anchors.fill: parent
        focus: true
        readonly property var selection: picks
        SelectionBand {
            anchors.fill: parent
            view: surface
            itemAt: (x, y) => desk.entryAt(x, y)
            rowsIn: rect => {
                const rows = [];
                for (let i = 0; i < desk.entries.length; ++i) {
                    const e = desk.entries[i];
                    if (e.kind !== "file") continue;
                    const p = desk.placed[i];
                    const box = Qt.rect(p[0] + 10, p[1], desk.cellWidth - 20, desk.cellHeight - 10);
                    if (box.x < rect.x + rect.width && box.x + box.width > rect.x && box.y < rect.y + rect.height && box.y + box.height > rect.y)
                        rows.push(e.row);
                }
                return rows;
            }
            onEmptyClicked: (at, button) => {
                desk.clearAll();
                if (desk.expandedStack !== "") { desk.expandedStack = ""; desk.rebuild(); }
                if (button === Qt.RightButton) { desk.menuPoint = at; backgroundMenu.popup(at.x, at.y); }
            }
        }

        Keys.onPressed: event => {
            const ctrl = event.modifiers & Qt.ControlModifier;
            const items = desk.selectedItems(), urls = items.map(i => i.url);
            if (ctrl && event.key === Qt.Key_Backspace) host.trash(urls);
            else if (ctrl && event.key === Qt.Key_A) picks.all(desktopFolder.count);
            else if (ctrl && event.key === Qt.Key_C) host.copyToClipboard(urls, false);
            else if (ctrl && event.key === Qt.Key_X) host.copyToClipboard(urls, true);
            else if (ctrl && event.key === Qt.Key_V) host.paste(desk.desktopUrl);
            else if (ctrl && event.key === Qt.Key_D) host.duplicate(urls);
            else if (ctrl && event.key === Qt.Key_Z) host.undo();
            else if (ctrl && event.key === Qt.Key_J) viewOptions.show();
            else if (ctrl && event.key === Qt.Key_I) desk.getInfo(items.length ? items : [desktopFolder.selfItem()]);
            else if (ctrl && (event.modifiers & Qt.ShiftModifier) && event.key === Qt.Key_N) desk.newFolderAt(desk.width - desk.cellWidth, desk.margin);
            else if (ctrl && (event.key === Qt.Key_O || event.key === Qt.Key_Down)) items.forEach(i => desk.openItem(i));
            else if (event.key === Qt.Key_Space && items.length) quickLook.toggle(items[0]);
            else if (event.key === Qt.Key_Return && items.length === 1) rename.start(items[0]);
            else if (event.key === Qt.Key_Escape) desk.clearAll();
            else if (!ctrl && desk.navigate(event)) {}
            else if (desk.ignoredKey(event.key)) return;
            else desk.alert();
            event.accepted = true;
        }
    }

    // ---- Keys with nothing to do beep, as on macOS -----------------------------------------
    // Letters pick an icon by name and the arrows and Tab move between icons,
    // as Finder's desktop does; any other key that does nothing plays the
    // alert sound and flashes the screen.
    AlertFlash { id: alertFlash; screen: desk.screen }
    function alert() {
        host.playSound("bell");
        if (host.setting("FlashOnAlert", true)) alertFlash.flash();
    }
    function ignoredKey(key) {
        return [Qt.Key_Shift, Qt.Key_Control, Qt.Key_Meta, Qt.Key_Alt, Qt.Key_AltGr, Qt.Key_CapsLock, Qt.Key_NumLock,
                Qt.Key_ScrollLock, Qt.Key_Super_L, Qt.Key_Super_R, Qt.Key_Hyper_L, Qt.Key_Hyper_R, Qt.Key_unknown].indexOf(key) >= 0
            || (key >= Qt.Key_F1 && key <= Qt.Key_F35)
            || key >= Qt.Key_Back;    // media, volume, brightness and other system keys
    }
    property string typed: ""
    Timer { id: typedReset; interval: 1000; onTriggered: desk.typed = "" }
    function selectEntry(i) { volumeSelected = -1; picks.only(entries[i].row); }
    function navigate(event) {
        const files = [];
        entries.forEach((e, i) => { if (e.kind === "file") files.push({ e: e, i: i }); });
        const byName = () => files.slice().sort((a, b) => a.e.item.name.localeCompare(b.e.item.name, undefined, { numeric: true, sensitivity: "base" }));
        const text = event.text;
        const typing = text.length === 1 && text > " " && !(event.modifiers & (Qt.AltModifier | Qt.MetaModifier));
        const step = { [Qt.Key_Left]: [-1, 0], [Qt.Key_Right]: [1, 0], [Qt.Key_Up]: [0, -1], [Qt.Key_Down]: [0, 1] }[event.key];
        const tab = event.key === Qt.Key_Tab || event.key === Qt.Key_Backtab;
        if (!typing && !step && !tab) return false;
        if (!files.length) { alert(); return true; }
        const current = files.find(f => f.e.row === picks.current);
        if (typing) {
            // The first name at or after what was typed (within a second), as Finder does.
            typed += text; typedReset.restart();
            const names = byName();
            const hit = names.find(f => f.e.item.name.localeCompare(typed, undefined, { numeric: true, sensitivity: "base" }) >= 0
                                        || f.e.item.name.toLowerCase().startsWith(typed.toLowerCase()));
            selectEntry((hit || names[names.length - 1]).i);
        } else if (tab) {
            const names = byName(), n = names.length;
            const at = current ? names.indexOf(current) : -1;
            selectEntry(names[at < 0 ? 0 : (at + (event.key === Qt.Key_Tab ? 1 : n - 1)) % n].i);
        } else if (!current) {
            // Nothing picked yet: the top icon of the rightmost column.
            selectEntry(files.slice().sort((a, b) => (placed[b.i][0] - placed[a.i][0]) || (placed[a.i][1] - placed[b.i][1]))[0].i);
        } else {
            // The nearest icon that way, favouring ones in line.
            const [cx, cy] = placed[current.i];
            let best = null, score = Infinity;
            for (const f of files) {
                const dx = placed[f.i][0] - cx, dy = placed[f.i][1] - cy;
                const along = dx * step[0] + dy * step[1], across = Math.abs(dx * step[1] + dy * step[0]);
                if (along > 1 && along + across * 3 < score) { score = along + across * 3; best = f; }
            }
            if (best) selectEntry(best.i);
        }
        return true;
    }
    function entryAt(x, y) {
        for (let i = entries.length - 1; i >= 0; --i) {
            const p = placed[i];
            if (x >= p[0] + 8 && x < p[0] + cellWidth - 8 && y >= p[1] && y < p[1] + cellHeight - 6) return i;
        }
        return -1;
    }
    function openItem(item) {
        if (item.isDir) host.newWindow(item.url); else host.open(item.url);
    }
    function newFolderAt(x, y) {
        const name = host.newFolder(desk.desktopUrl, qsTr("untitled folder"));
        if (sortBy === "none" && !useStacks) placeAt(name, x, y);
    }
    function volumeIcon(v) {
        if (v.category === "harddisks") return Qt.resolvedUrl("icons/disk-internal.svg");
        if (v.category === "external") return Qt.resolvedUrl("icons/disk-external.svg");
        if (v.category === "servers") return "network-server";
        return v.iconName || "media-optical";
    }
    // A drive that isn't mounted has no folder yet: mount it, then open it.
    property int pendingOpenRow: -1
    function openVolume(v) {
        if (!v.mounted) {
            pendingOpenRow = v.row;
            places.mount(v.row);
            return;
        }
        host.newWindow(String(v.url) === "file:///" ? host.macintoshHD() : v.url);
    }
    Connections {
        target: places
        function onVolumeMounted(row, url) {
            if (row !== desk.pendingOpenRow) return;
            desk.pendingOpenRow = -1;
            host.newWindow(url);
        }
        function onMountFailed(message) { desk.pendingOpenRow = -1; }
    }

    // ---- The icons ------------------------------------------------------------------------
    Repeater {
        model: keysModel
        delegate: Item {
            id: slot
            required property string key
            readonly property var entry: desk.entryByKey[key] ?? ({})
            readonly property var spot: desk.spotByKey[key] ?? [0, 0]
            property bool ready: false
            property bool dragging: false
            Component.onCompleted: {
                const from = desk.originFor(key);
                if (from) { x = from[0]; y = from[1]; }
                ready = true;
                x = Qt.binding(() => spot[0]);
                y = Qt.binding(() => spot[1]);
            }
            readonly property var item: entry.kind === "file" ? entry.item : null
            readonly property bool selected: entry.kind === "file" ? picks.has(entry.row)
                : entry.kind === "volume" ? desk.volumeSelected === desk.volumes.indexOf(entry.volume)
                : desk.expandedStack === entry.title
            x: spot[0]
            y: spot[1]
            width: desk.cellWidth
            height: desk.cellHeight
            Behavior on x { enabled: slot.ready && !slot.dragging; NumberAnimation { duration: 260; easing.type: Easing.OutCubic } }
            Behavior on y { enabled: slot.ready && !slot.dragging; NumberAnimation { duration: 260; easing.type: Easing.OutCubic } }

            // The picture box (a pile of thumbnails for a stack).
            Item {
                id: pictureBox
                width: desk.iconSize; height: desk.iconSize
                x: desk.labelRight ? 6 : (parent.width - width) / 2
                y: desk.labelRight ? (parent.height - height) / 2 : 6
                opacity: dragger.dragging && slot.selected ? 0.45 : 1
                Rectangle {
                    anchors.centerIn: parent
                    width: parent.width + 12; height: parent.height + 8
                    radius: 8
                    color: slot.selected ? Qt.rgba(0, 0, 0, 0.28) : "transparent"
                    border.color: slot.selected ? Qt.rgba(1, 1, 1, 0.35) : "transparent"
                }
                Kirigami.Icon {
                    anchors.fill: parent
                    visible: slot.entry.kind === "volume"
                    source: slot.entry.kind === "volume" ? desk.volumeIcon(slot.entry.volume) : ""
                }
                FileIcon {
                    anchors.fill: parent
                    visible: slot.entry.kind === "file"
                    url: slot.item ? slot.item.url : ""
                    iconName: slot.item ? slot.item.iconName : ""
                    mimeType: slot.item ? slot.item.mimeType : ""
                    glyph: slot.item ? (slot.item.glyph || "") : ""
                    preview: !!slot.item && !slot.item.isDir && desk.iconPreview
                }
                Repeater {
                    model: slot.entry.kind === "stack" ? Math.min(3, slot.entry.members.length) : 0
                    delegate: FileIcon {
                        required property int index
                        readonly property var member: slot.entry.members[Math.min(2, slot.entry.members.length - 1) - index].item
                        anchors.centerIn: parent
                        anchors.verticalCenterOffset: -index * 3
                        width: parent.width * 0.86; height: width
                        rotation: index === Math.min(2, slot.entry.members.length - 1) ? 0 : (index % 2 ? 6 : -6)
                        url: member.url
                        iconName: member.iconName
                        mimeType: member.mimeType
                        preview: desk.iconPreview
                    }
                }
            }
            // Name (blue pill when selected), tags and item info.
            readonly property string label: entry.kind === "stack" ? entry.title : entry.kind === "volume" ? entry.volume.name : (item ? item.name : "")
            readonly property string info: !desk.itemInfo ? ""
                : entry.kind === "volume" ? (entry.volume.capacity || "")
                : entry.kind === "stack" ? (entry.members.length === 1 ? qsTr("1 item") : qsTr("%1 items").arg(entry.members.length))
                : (item ? (item.itemInfo || "") : "")
            // macOS: dark labels where the wallpaper behind them is light,
            // white (with a shadow) where it's dark. Selected: white on the pill.
            readonly property bool lightBehind: {
                wallpaper.revision;
                const w = Math.min(name.contentWidth + 6, name.width);
                const l = wallpaper.luma(slot.x + name.x + (name.width - w) / 2, slot.y + name.y, w,
                                         name.contentHeight + (infoText.visible ? infoText.contentHeight + 1 : 0), desk.width, desk.height);
                return l > 0.6;
            }
            readonly property bool darkInk: lightBehind && !slot.selected
            Rectangle {
                x: name.x + (desk.labelRight ? -4 : (name.width - width) / 2)
                y: name.y - 1
                width: Math.min(name.contentWidth + 10, slot.width - 6)
                height: name.contentHeight + 3
                radius: 4
                color: slot.selected && slot.entry.kind !== "stack" ? Kirigami.Theme.highlightColor : "transparent"
            }
            TagDots {
                visible: !!slot.item
                tags: slot.item ? (slot.item.tags || []) : []
                x: desk.labelRight ? name.x + name.contentWidth + 4 : name.x + (name.width - name.contentWidth) / 2 - width - 3
                y: name.y + 3
            }
            Text {
                id: name
                x: desk.labelRight ? pictureBox.x + pictureBox.width + 10 : 6
                y: desk.labelRight ? (parent.height - contentHeight) / 2 - (infoText.visible ? 7 : 0) : pictureBox.y + pictureBox.height + 5
                width: desk.labelRight ? parent.width - x - 6 : parent.width - 12
                horizontalAlignment: desk.labelRight ? Text.AlignLeft : Text.AlignHCenter
                text: slot.label
                wrapMode: Text.Wrap
                maximumLineCount: 2
                elide: Text.ElideMiddle
                color: slot.darkInk ? Qt.rgba(0, 0, 0, 0.88) : "white"
                font.pixelSize: desk.textSize
                font.weight: Font.DemiBold
                style: slot.selected || slot.darkInk ? Text.Normal : Text.Raised
                styleColor: Qt.rgba(0, 0, 0, 0.75)
            }
            Text {
                id: infoText
                visible: slot.info !== ""
                x: name.x
                y: name.y + name.contentHeight + 1
                width: name.width
                horizontalAlignment: name.horizontalAlignment
                text: slot.info
                color: slot.entry.kind === "file" && slot.item && slot.item.isDir
                    ? (slot.darkInk ? Qt.darker(Kirigami.Theme.highlightColor, 1.3) : Qt.lighter(Kirigami.Theme.highlightColor, 1.5))
                    : slot.darkInk ? Qt.rgba(0, 0, 0, 0.6) : "white"
                font.pixelSize: Math.max(9, desk.textSize - 2)
                font.weight: Font.DemiBold
                style: slot.darkInk ? Text.Normal : Text.Raised
                styleColor: Qt.rgba(0, 0, 0, 0.75)
            }

            FolderDrop {
                anchors.fill: parent
                enabled: slot.entry.kind === "volume" || (!!slot.item && slot.item.isDir && !slot.selected)
                target: slot.entry.kind === "volume" ? slot.entry.volume.url : (slot.item ? slot.item.url : "")
            }
            // Files: select, open, drag (move on the desktop, or anywhere else).
            ItemDragger {
                id: dragger
                anchors.fill: parent
                enabled: slot.entry.kind === "file"
                row: slot.entry.row ?? -1
                selection: picks
                folderModel: desktopFolder
                dragIcon: pictureBox
                onDraggingChanged: {
                    if (dragging) { desk.internalDrag = true; desk.dragStart = pressScene; }
                    else Qt.callLater(() => desk.internalDrag = false);
                }
                onItemClicked: (modifiers, button, at) => {
                    desk.volumeSelected = -1;
                    if (button === Qt.RightButton) {
                        if (!slot.selected) picks.only(slot.entry.row);
                        const p = slot.mapToItem(surface, at.x, at.y);
                        desk.prepareItemMenu();
                        itemMenu.popup(p.x, p.y);
                        return;
                    }
                    picks.click(slot.entry.row, modifiers);
                    surface.forceActiveFocus();
                }
                onItemDoubleClicked: desk.openItem(slot.item)
            }
            // Disks and stacks. Disks can be dragged around the desktop, as files can.
            MouseArea {
                id: diskArea
                anchors.fill: parent
                enabled: slot.entry.kind !== "file"
                acceptedButtons: Qt.LeftButton | Qt.RightButton
                preventStealing: true
                property point grab
                property point origin
                property bool moving: false
                readonly property bool movable: slot.entry.kind === "volume" && !desk.useStacks && desk.sortBy === "none"
                onPressed: mouse => {
                    picks.clear();
                    desk.volumeSelected = slot.entry.kind === "volume" ? desk.volumes.indexOf(slot.entry.volume) : -1;
                    surface.forceActiveFocus();
                    grab = mapToItem(null, mouse.x, mouse.y);
                    origin = Qt.point(slot.x, slot.y);
                    moving = false;
                }
                onPositionChanged: mouse => {
                    if (!movable || !(mouse.buttons & Qt.LeftButton)) return;
                    const now = mapToItem(null, mouse.x, mouse.y);
                    const dx = now.x - grab.x, dy = now.y - grab.y;
                    if (!moving && Math.abs(dx) + Math.abs(dy) < 6) return;
                    moving = true;
                    slot.dragging = true;
                    slot.z = 10;
                    slot.x = origin.x + dx;
                    slot.y = origin.y + dy;
                }
                onReleased: mouse => {
                    slot.dragging = false;
                    if (!moving) return;
                    // Remember where it was dropped, then let the layout place it there.
                    desk.positions[slot.key] = [Math.max(0, Math.min(desk.width - desk.cellWidth, slot.x)),
                                                Math.max(0, Math.min(desk.height - desk.cellHeight, slot.y))];
                    desk.savePositions();
                    slot.z = 0;
                    slot.x = Qt.binding(() => slot.spot[0]);
                    slot.y = Qt.binding(() => slot.spot[1]);
                    desk.rebuild();
                    Qt.callLater(() => moving = false);
                }
                onClicked: mouse => {
                    if (moving) return;
                    if (slot.entry.kind === "stack" && mouse.button === Qt.LeftButton) {
                        // A stack fans out in place; click again to fold it.
                        desk.expandedStack = desk.expandedStack === slot.entry.title ? "" : slot.entry.title;
                        desk.rebuild();
                        return;
                    }
                    if (slot.entry.kind === "volume" && mouse.button === Qt.RightButton) {
                        volumeMenu.volume = slot.entry.volume;
                        const p = mapToItem(surface, mouse.x, mouse.y);
                        volumeMenu.popup(p.x, p.y);
                    }
                }
                onDoubleClicked: if (slot.entry.kind === "volume" && !moving) desk.openVolume(slot.entry.volume)
            }
        }
    }

    // ---- Menus --------------------------------------------------------------------------------
    // Open With and KDE's file actions (Quick Actions, Services), as in Pantry's windows.
    property var menuApps: []
    readonly property var hiddenGroups: ["Share", "Compress", "Activities", "Assign Tags", "Open With"]
    Component { id: dynMenu; PantryMenu {} }
    Component { id: dynItem; PantryMenuItem {} }
    Component { id: dynSeparator; PantrySeparator {} }
    function fillActions(menu, entries, created) {
        let lastWasSeparator = true;
        for (const e of entries) {
            if (e.separator) {
                if (!lastWasSeparator) { const sep = dynSeparator.createObject(menu); menu.addItem(sep); created.push(sep); lastWasSeparator = true; }
                continue;
            }
            if (hiddenGroups.indexOf(e.text) >= 0 || /Loading/.test(e.text)) continue;
            if (e.submenu) {
                const sub = dynMenu.createObject(menu, { title: e.text });
                fillActions(sub, e.submenu, created);
                if (sub.count === 0) { sub.destroy(); continue; }
                menu.addMenu(sub);
                created.push(sub);
            } else {
                const item = dynItem.createObject(menu, { text: e.text, enabled: e.enabled !== false });
                item.icon.name = e.icon || "";
                item.triggered.connect(() => host.triggerFileAction(e.id));
                menu.addItem(item);
                created.push(item);
            }
            lastWasSeparator = false;
        }
    }
    function refillActions(menu, entries) {
        for (const o of menu.created) { if (o.subMenu === undefined && o.count !== undefined) menu.removeMenu(o); else menu.removeItem(o); o.destroy(); }
        const created = [];
        fillActions(menu, entries, created);
        menu.created = created;
    }
    function prepareItemMenu() {
        const items = selectedItems();
        const urls = items.map(i => i.url);
        menuApps = items.length === 1 && !items[0].isDir ? host.openWithApps(items[0].mimeType) : [];
        refillActions(itemQuickActions, host.fileActions(urls, "plugins"));
        refillActions(itemServices, host.fileActions(urls, "services"));
    }
    PantryMenu {
        id: itemMenu
        PantryMenuItem { text: qsTr("Open"); icon.name: "document-open-symbolic"; onTriggered: desk.selectedItems().forEach(i => desk.openItem(i)) }
        PantryMenu {
            id: openWith
            title: qsTr("Open With")
            Instantiator {
                model: desk.menuApps
                delegate: PantryMenuItem {
                    required property var modelData
                    required property int index
                    text: index === 0 ? qsTr("%1 (default)").arg(modelData.name) : modelData.name
                    icon.name: modelData.icon
                    onTriggered: host.openWithApp(desk.selectedUrls(), modelData.id)
                }
                onObjectAdded: (index, object) => openWith.insertItem(index, object)
                onObjectRemoved: (index, object) => openWith.removeItem(object)
            }
            PantrySeparator {}
            PantryMenuItem { text: qsTr("Other…"); onTriggered: host.chooseApp(desk.selectedUrls()) }
        }
        PantrySeparator {}
        PantryMenuItem { text: qsTr("Move to Trash"); icon.name: "user-trash-symbolic"; onTriggered: host.trash(desk.selectedUrls()) }
        PantrySeparator {}
        PantryMenuItem { text: qsTr("Get Info"); icon.name: "help-about-symbolic"; onTriggered: desk.getInfo(desk.selectedItems()) }
        // KDE's full Properties dialog (permissions, owner, checksums), as in Dolphin.
        PantryMenuItem { text: qsTr("Properties…"); icon.name: "document-properties-symbolic"; onTriggered: host.showProperties(desk.selectedUrls()) }
        PantryMenuItem { text: qsTr("Rename"); icon.name: "edit-rename-symbolic"; enabled: picks.count === 1; onTriggered: rename.start(desk.selectedItems()[0]) }
        PantryMenuItem {
            text: picks.count === 1 ? qsTr("Compress “%1”").arg(desk.selectedItems()[0]?.name ?? "") : qsTr("Compress %1 Items").arg(picks.count)
            icon.name: "archive-insert-symbolic"
            onTriggered: host.compress(desk.selectedUrls())
        }
        PantryMenuItem { text: qsTr("Duplicate"); icon.name: "edit-copy-symbolic"; onTriggered: host.duplicate(desk.selectedUrls()) }
        PantryMenuItem { text: qsTr("Make Alias"); icon.name: "insert-link-symbolic"; onTriggered: host.makeAlias(desk.selectedUrls()) }
        PantryMenuItem { text: qsTr("Quick Look"); icon.name: "view-visible-symbolic"; onTriggered: quickLook.toggle(desk.selectedItems()[0]) }
        PantryMenuItem {
            visible: picks.count === 1 && !!desk.selectedItems()[0] && desk.selectedItems()[0].isDir
            text: qsTr("Open in Terminal"); icon.name: "utilities-terminal-symbolic"
            onTriggered: host.openTerminal(desk.selectedItems()[0].url)
        }
        PantrySeparator {}
        PantryMenuItem { text: qsTr("Cut"); icon.name: "edit-cut-symbolic"; onTriggered: host.copyToClipboard(desk.selectedUrls(), true) }
        PantryMenuItem { text: qsTr("Copy"); icon.name: "edit-copy-symbolic"; onTriggered: host.copyToClipboard(desk.selectedUrls(), false) }
        PantryMenuItem {
            text: picks.count === 1 ? qsTr("Copy “%1” as Pathname").arg(desk.selectedItems()[0]?.name ?? "") : qsTr("Copy %1 Items as Pathnames").arg(picks.count)
            icon.name: "edit-copy-path-symbolic"
            onTriggered: host.copyPaths(desk.selectedUrls())
        }
        PantrySeparator {}
        Item {
            implicitWidth: 230
            implicitHeight: 30
            Row {
                x: 32
                anchors.verticalCenter: parent.verticalCenter
                spacing: 9
                Repeater {
                    model: ["Red", "Orange", "Yellow", "Green", "Blue", "Purple", "Gray"]
                    delegate: Rectangle {
                        required property string modelData
                        width: 15; height: 15; radius: 7.5
                        color: tagColors.swatches[modelData]
                        border.width: dot.containsMouse ? 2 : 0
                        border.color: "white"
                        MouseArea {
                            id: dot
                            anchors.fill: parent
                            anchors.margins: -3
                            hoverEnabled: true
                            onClicked: { host.toggleTag(desk.selectedUrls(), parent.modelData); itemMenu.close(); }
                        }
                    }
                }
            }
        }
        PantryMenuItem {
            // macOS 26: a folder's colour and an emoji or symbol on it.
            readonly property var folders: itemMenu.visible ? desk.selectedItems().filter(i => i && i.isDir && String(i.url).startsWith("file:")) : []
            visible: folders.length > 0 && folders.length === picks.count
            text: qsTr("Customize Folder…")
            icon.name: "tag-symbolic"
            onTriggered: customizeFolder.openFor(folders, Qt.point(itemMenu.x + itemMenu.width / 2, itemMenu.y))
        }
        PantrySeparator {}
        PantryMenu { id: itemQuickActions; title: qsTr("Quick Actions"); property var created: [] }
        PantrySeparator {}
        PantryMenu { id: itemServices; title: qsTr("Services"); property var created: [] }
    }
    TagDots { id: tagColors; visible: false }

    readonly property var sortKeys: [
        { key: "none", text: qsTr("None") }, { key: "name", text: qsTr("Name") }, { key: "kind", text: qsTr("Kind") },
        { key: "opened", text: qsTr("Date Last Opened") }, { key: "added", text: qsTr("Date Added") },
        { key: "modified", text: qsTr("Date Modified") }, { key: "created", text: qsTr("Date Created") },
        { key: "size", text: qsTr("Size") }, { key: "tags", text: qsTr("Tags") },
    ]
    PantryMenu {
        id: backgroundMenu
        PantryMenuItem { text: qsTr("New Folder"); icon.name: "folder-new-symbolic"; onTriggered: desk.newFolderAt(desk.menuPoint.x, desk.menuPoint.y) }
        PantrySeparator {}
        PantryMenuItem { text: qsTr("Get Info"); icon.name: "help-about-symbolic"; onTriggered: desk.getInfo([desktopFolder.selfItem()]) }
        PantryMenuItem { text: qsTr("Properties…"); icon.name: "document-properties-symbolic"; onTriggered: host.showProperties([desk.desktopUrl]) }
        PantryMenuItem { text: qsTr("Open in Terminal"); icon.name: "utilities-terminal-symbolic"; onTriggered: host.openTerminal(desk.desktopUrl) }
        PantryMenuItem { text: qsTr("Change Wallpaper…"); icon.name: "preferences-desktop-wallpaper-symbolic"; onTriggered: host.changeWallpaper() }
        PantryMenuItem { text: qsTr("Edit Widgets…"); icon.name: "widget-alternatives"; onTriggered: host.editWidgets() }
        PantrySeparator {}
        PantryMenuItem { text: qsTr("Use Stacks"); checkable: true; checked: desk.useStacks; onTriggered: host.setSetting("DesktopStacks", !desk.useStacks) }
        PantryMenu {
            title: desk.useStacks ? qsTr("Group Stacks By") : qsTr("Sort By")
            Repeater {
                model: desk.useStacks ? desk.sortKeys.filter(k => ["kind", "opened", "added", "modified", "created", "tags"].indexOf(k.key) >= 0) : desk.sortKeys
                delegate: PantryMenuItem {
                    required property var modelData
                    text: modelData.text
                    checkable: true
                    checked: desk.useStacks ? desk.stackGroup === modelData.key : desk.sortBy === modelData.key
                    onTriggered: host.setSetting(desk.useStacks ? "DesktopStackGroup" : "DesktopSortBy", modelData.key)
                }
            }
        }
        PantryMenuItem { visible: !desk.useStacks; enabled: desk.sortBy === "none"; text: qsTr("Clean Up"); onTriggered: desk.cleanUp("") }
        PantryMenu {
            title: qsTr("Clean Up By")
            enabled: !desk.useStacks && desk.sortBy === "none"
            Repeater {
                model: desk.sortKeys.filter(k => k.key !== "none")
                delegate: PantryMenuItem {
                    required property var modelData
                    text: modelData.text
                    onTriggered: desk.cleanUp(modelData.key)
                }
            }
        }
        PantryMenuItem { text: qsTr("Show View Options"); onTriggered: viewOptions.show() }
        PantrySeparator {}
        PantryMenuItem { text: qsTr("Paste Item"); icon.name: "edit-paste-symbolic"; onTriggered: host.paste(desk.desktopUrl) }
    }

    PantryMenu {
        id: volumeMenu
        property var volume: null
        PantryMenuItem { text: qsTr("Open"); icon.name: "document-open-symbolic"; onTriggered: desk.openVolume(volumeMenu.volume) }
        PantryMenuItem {
            visible: !!volumeMenu.volume && !volumeMenu.volume.mounted
            text: qsTr("Mount “%1”").arg(volumeMenu.volume ? volumeMenu.volume.name : "")
            icon.name: "drive-harddisk-symbolic"
            onTriggered: places.mount(volumeMenu.volume.row)
        }
        PantrySeparator { visible: !!volumeMenu.volume && volumeMenu.volume.ejectable }
        PantryMenuItem {
            visible: !!volumeMenu.volume && volumeMenu.volume.ejectable
            text: qsTr("Eject “%1”").arg(volumeMenu.volume ? volumeMenu.volume.name : "")
            icon.name: "media-eject-symbolic"
            onTriggered: places.eject(volumeMenu.volume.row)
        }
    }

    // ---- Rename, Get Info, Quick Look, View Options -------------------------------------------
    QQC2.Popup {
        id: rename
        property var item: null
        function start(target) {
            item = target;
            field.text = target.fileName || target.name;
            open();
            const dot = field.text.lastIndexOf(".");
            field.select(0, dot > 0 ? dot : field.text.length);
            field.forceActiveFocus();
        }
        anchors.centerIn: parent
        modal: true
        width: 340
        padding: 14
        background: Rectangle { radius: 14; color: Ink.raised; border.color: Ink.wash(0.12) }
        contentItem: QQC2.TextField {
            id: field
            onAccepted: {
                rename.close();
                // Keep its place under the new name.
                const old = rename.item.fileName || rename.item.name;
                if (desk.positions[old]) { desk.positions[text] = desk.positions[old]; delete desk.positions[old]; desk.savePositions(); }
                host.rename(rename.item.url, text);
            }
            Keys.onEscapePressed: rename.close()
        }
    }
    Component { id: infoWindow; InfoWindow {} }
    function getInfo(items) { for (const item of items) app.keep(infoWindow.createObject(null, { item: item })); }
    QuickLook {
        id: quickLook
        onStep: delta => {
            if (desktopFolder.count === 0) return;
            const to = Math.max(0, Math.min(desktopFolder.count - 1, (picks.current >= 0 ? picks.current : -1) + delta));
            picks.only(to);
            quickLook.item = desktopFolder.get(to);
        }
    }
    DesktopViewOptions { id: viewOptions }
    CustomizeFolder { id: customizeFolder }
}
