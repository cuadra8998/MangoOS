// SPDX-License-Identifier: GPL-3.0-or-later
// MangoOS Pantry - a window shaped like macOS 26's file manager: a frameless window with its
// own traffic lights inside a floating glass sidebar, a capsule toolbar,
// the folder's contents, and a path bar and status bar at the bottom.
import QtQuick
import QtQuick.Shapes as Shapes
import QtQuick.Controls as QQC2
import QtQuick.Window
import QtCore
import org.kde.kirigami as Kirigami
import org.mangoos.pantry
import org.kde.mac.tahoe.launcher as Native
import Qt.labs.platform as Platform
import org.kde.purpose as Purpose

QQC2.ApplicationWindow {
    id: window
    width: 1000
    height: 620
    minimumWidth: 620
    minimumHeight: 360
    visible: true
    flags: Qt.Window | Qt.FramelessWindowHint
    color: "transparent"
    title: atLocalDrop ? qsTr("LocalDrop") : folder.title

    readonly property int radius: visibility === Window.Maximized ? 0 : 18  // inside KWin's 26-point squircle, which gives the final shape
    readonly property int sidebarWidth: 160
    property string viewMode: "icon"
    property bool showPathBar: false  // off by default, as on macOS
    // Remembered between windows, like macOS.
    Settings {
        id: saved
        category: "Pantry"
        property alias viewMode: window.viewMode
        property alias showPathBar: window.showPathBar
        // The window's size, saved only while it isn't maximized: a saved
        // maximized size opened the next window screen-sized but not
        // maximized, so it couldn't be made smaller with Zoom.
        property int width: 1000
        property int height: 620
    }
    property bool sizeRestored: false
    Component.onCompleted: {
        // A saved size as big as the screen (from before this fix) opens at
        // the default size instead.
        const fits = saved.width < Screen.desktopAvailableWidth - 40 && saved.height < Screen.desktopAvailableHeight - 40;
        width = Math.max(minimumWidth, fits ? saved.width : 1000);
        height = Math.max(minimumHeight, fits ? saved.height : 620);
        sizeRestored = true;
    }
    // Saved a moment after a resize (maximizing can change the size just
    // before the window reports it is maximized).
    onWidthChanged: if (sizeRestored) saveSize.restart()
    onHeightChanged: if (sizeRestored) saveSize.restart()
    Timer {
        id: saveSize
        interval: 400
        onTriggered: if (window.visibility === Window.Windowed) { saved.width = window.width; saved.height = window.height; }
    }

    // ---- Navigation ------------------------------------------------------------
    // The folder this window opens on (the running Pantry passes it).
    property url startUrl: host.startUrl
    onClosing: Qt.callLater(() => window.destroy())
    property var history: [startUrl]
    property int historyIndex: 0
    // LocalDrop (AirDrop, speaking LocalSend's protocol) is a place of its own, not a folder.
    readonly property bool atLocalDrop: String(history[historyIndex]) === "localdrop:"
    // Items chosen with Share > LocalDrop, waiting for a device.
    property var localDropItems: []
    function shareWithLocalDrop(items) {
        localDropItems = items.map(i => String(i.url !== undefined ? i.url : i));
        go("localdrop:");
    }
    // Tabs: each keeps its own history. The current tab's lives above.
    property var tabs: [{ history: [startUrl], historyIndex: 0 }]
    property int currentTab: 0
    function saveTab() {
        const list = tabs.slice();
        list[currentTab] = { history: history, historyIndex: historyIndex };
        tabs = list;
    }
    function showTab(i) {
        saveTab();
        currentTab = i;
        history = tabs[i].history;
        historyIndex = tabs[i].historyIndex;
        load(history[historyIndex]);
    }
    function newTab(url) {
        saveTab();
        tabs = tabs.concat([{ history: [url], historyIndex: 0 }]);
        showTab(tabs.length - 1);
    }
    function closeTab(i) {
        if (tabs.length <= 1) { window.close(); return; }
        saveTab();
        const list = tabs.slice();
        list.splice(i, 1);
        tabs = list;
        currentTab = -1;
        const next = Math.min(i, list.length - 1);
        currentTab = next;
        history = list[next].history;
        historyIndex = list[next].historyIndex;
        load(history[historyIndex]);
    }
    function tabTitle(i) {
        const t = i === currentTab ? { history: history, historyIndex: historyIndex } : tabs[i];
        if (String(t.history[t.historyIndex]) === "localdrop:") return qsTr("LocalDrop");
        const parts = host.pathParts(t.history[t.historyIndex]);
        return parts.length ? parts[parts.length - 1].name : "";
    }
    function go(url) {
        // The disk's top level reads like macOS (Applications, Library, …).
        if (String(url) === "file:///" || String(url) === "file:") url = host.macintoshHD();
        if (String(url) === String(folder.url)) return;
        const list = history.slice(0, historyIndex + 1);
        list.push(url);
        history = list;
        historyIndex = list.length - 1;
        load(url);
    }
    function load(url) {
        selection.clear();
        toolbar.searchText = "";
        if (String(url) === "localdrop:") return;  // the folder underneath stays loaded
        localDropItems = [];
        folder.url = url;
    }
    function back() { if (historyIndex > 0) { historyIndex--; load(history[historyIndex]); } }
    function forward() { if (historyIndex < history.length - 1) { historyIndex++; load(history[historyIndex]); } }
    function activate(row) { openItem(folder.get(row)); }
    function openItem(item) { if (item.isDir) go(item.url); else host.open(item.url); }
    // The selection as item maps (in Column view, the deepest column's).
    function selectedItems() {
        return viewMode === "column" ? columns.selectedItems() : selection.rows.map(r => folder.get(r));
    }
    function selectedUrls() { return selectedItems().map(i => i.url); }
    readonly property bool inTrash: String(folder.url).startsWith("trash:")
    function menuAt(row, at) {
        contextMenu.popupFor(row >= 0 ? selectedItems() : [], at);
    }
    // Arrow keys: Icon and Gallery move along the grid, List by row.
    function moveSelection(delta, extend) {
        if (folder.count === 0) return;
        const from = selection.current >= 0 ? selection.current : (delta > 0 ? -1 : folder.count);
        const to = Math.max(0, Math.min(folder.count - 1, from + delta));
        if (extend) selection.range(to); else selection.only(to);
        if (quickLook.visible) quickLook.item = folder.get(to);
    }

    FolderModel {
        id: folder
        // Opened at LocalDrop: the start folder waits underneath.
        url: String(window.startUrl) === "localdrop:" ? host.startUrl : window.startUrl
        onUrlChanged: selection.clear()
        showExtensions: host.setting("ShowExtensions", false)
        foldersFirst: host.setting("FoldersFirst", false)
    }
    Connections {
        target: host
        function onSettingsChanged() {
            folder.showExtensions = host.setting("ShowExtensions", false);
            folder.foldersFirst = host.setting("FoldersFirst", false);
        }
    }
    Selection { id: selection }

    // ---- Glass behind the sidebar ----------------------------------------------
    Native.ControlGlass {
        window: window
        maskWindow: false
        // In dark mode behind the whole window, for macOS's wallpaper tinting (below).
        // Open menus get glass too (as on macOS).
        surfaces: (Ink.dark
            ? [{ x: 0, y: 0, width: window.width, height: window.height, radius: window.radius }]
            : [{ x: 8, y: 8, width: window.sidebarWidth, height: window.height - 16, radius: 18 }])
            .concat(MenuGlass.surfaces(window))
    }

    // The window: an opaque body with rounded corners, with the sidebar's
    // shape cut out so the glass behind it shows through (as on macOS).
    function roundedRect(x, y, w, h, r) {
        return `M ${x + r} ${y} H ${x + w - r} A ${r} ${r} 0 0 1 ${x + w} ${y + r} V ${y + h - r}`
             + ` A ${r} ${r} 0 0 1 ${x + w - r} ${y + h} H ${x + r} A ${r} ${r} 0 0 1 ${x} ${y + h - r}`
             + ` V ${y + r} A ${r} ${r} 0 0 1 ${x + r} ${y} Z`;
    }
    Shapes.Shape {
        id: body
        anchors.fill: parent
        preferredRendererType: Shapes.Shape.CurveRenderer
        Shapes.ShapePath {
            // As macOS 26's file manager: white in light mode; in dark a dark gray that lets
            // a trace of the wallpaper through (33,38,39 over a dark blue one).
            fillColor: Ink.dark ? Qt.rgba(0.114, 0.118, 0.122, 0.96) : "white"
            strokeColor: "transparent"
            fillRule: Shapes.ShapePath.OddEvenFill
            PathSvg {
                path: window.roundedRect(0, 0, window.width, window.height, window.radius)
                    + " " + window.roundedRect(8, 8, window.sidebarWidth, window.height - 16, 18)
            }
        }
    }
    Rectangle {
        anchors.fill: parent
        radius: window.radius
        color: "transparent"
        border.color: Ink.wash(0.1)
    }
    Rectangle {
        // macOS 26's sidebar glass, the same in every MangoOS app: dark, a near-
        // neutral dark gray with a trace of the wallpaper (macOS: 29,34,35 over a
        // lake); light, near-white tinted by the wallpaper (macOS: ~235,249,253).
        // One point past the glass on every side, covering its bright rim.
        x: 7; y: 7
        width: window.sidebarWidth + 2
        height: window.height - 14
        radius: 19
        // Unfocused, macOS draws the sidebar solid, without the wallpaper
        // (light: 245; selection, traffic lights gray).
        color: window.active ? (Ink.dark ? Qt.rgba(0.1, 0.105, 0.11, 0.9) : Qt.rgba(0.97, 0.98, 0.99, 0.86))
                             : (Ink.dark ? Qt.rgba(0.125, 0.13, 0.137, 1) : Qt.rgba(0.96, 0.96, 0.96, 1))
        Behavior on color { ColorAnimation { duration: 180 } }
        border.color: Ink.wash(0.08)
    }

    Sidebar {
        id: sidebar
        x: 8; y: 8
        width: window.sidebarWidth
        height: window.height - 16
        currentUrl: window.atLocalDrop ? "localdrop:" : folder.url
        onPlaceClicked: url => window.go(url)
        onLocalDropRequested: urls => window.shareWithLocalDrop(urls)
    }

    // ---- Content ----------------------------------------------------------------
    Item {
        id: content
        anchors.left: sidebar.right
        anchors.right: parent.right
        anchors.top: parent.top
        anchors.bottom: parent.bottom
        anchors.leftMargin: 4

        Toolbar {
            id: toolbar
            width: parent.width
            height: 56
            title: window.atLocalDrop ? qsTr("LocalDrop") : folder.title
            titleIcon: window.atLocalDrop ? "qrc:/qml/icons/localdrop.svg" : ""
            canBack: window.historyIndex > 0
            canForward: window.historyIndex < window.history.length - 1
            viewMode: window.viewMode
            onBack: window.back()
            onForward: window.forward()
            onViewChosen: mode => window.viewMode = mode
            onSearchTextChanged: folder.setSearch(searchText)
            onActionMenu: at => contextMenu.popupFor(window.selectedItems(), mapToItem(window.contentItem, at.x, at.y))
            onGroupMenu: at => sortMenu.popup(mapToItem(window.contentItem, at.x, at.y))
            // Drag the window by its toolbar, double-click to zoom.
            DragHandler {
                target: null
                onActiveChanged: if (active) window.startSystemMove()
            }
            TapHandler {
                onDoubleTapped: window.visibility === Window.Maximized ? window.showNormal() : window.showMaximized()
            }
        }

        // The tab bar appears once there are two or more tabs.
        Row {
            id: tabBar
            anchors.top: toolbar.bottom
            x: 12
            width: parent.width - 24
            height: window.tabs.length > 1 ? 32 : 0
            visible: height > 0
            spacing: 6
            Repeater {
                model: window.tabs.length
                delegate: Rectangle {
                    id: tab
                    required property int index
                    readonly property bool current: index === window.currentTab
                    width: (tabBar.width - 6 * (window.tabs.length - 1)) / window.tabs.length
                    height: 28
                    radius: 14
                    color: current ? Ink.wash(0.14) : (tabHover.hovered ? Ink.wash(0.07) : Ink.wash(0.03))
                    Text {
                        anchors.centerIn: parent
                        width: Math.min(implicitWidth, parent.width - 50)
                        elide: Text.ElideMiddle
                        text: { window.history; window.historyIndex; return window.tabTitle(tab.index); }
                        color: Ink.wash(tab.current ? 0.95 : 0.6)
                        font.pixelSize: 12
                    }
                    Text {
                        visible: tabHover.hovered
                        x: 10
                        anchors.verticalCenter: parent.verticalCenter
                        text: "×"
                        color: Ink.wash(0.7)
                        font.pixelSize: 14
                        TapHandler { onTapped: window.closeTab(tab.index) }
                    }
                    HoverHandler { id: tabHover }
                    TapHandler { onTapped: if (!tab.current) window.showTab(tab.index) }
                }
            }
        }

        LocalDropView {
            anchors.top: tabBar.bottom
            anchors.bottom: footer.top
            width: parent.width
            visible: window.atLocalDrop
            staged: window.localDropItems
            onUnstage: { window.localDropItems = []; window.back(); }
        }
        // The Trash's floating banner (what emptying does) with the Empty
        // Trash button beside it (2026-12-30).
        Row {
            id: trashBanner
            z: 2
            visible: window.inTrash && !window.atLocalDrop
            anchors.top: tabBar.bottom
            anchors.topMargin: 8
            anchors.horizontalCenter: parent.horizontalCenter
            height: 36
            spacing: 8
            property int days: 0
            onVisibleChanged: if (visible) days = host.trashLifetime()
            Rectangle {
                height: parent.height
                width: Math.min(bannerText.implicitWidth + 32, content.width - emptyButton.width - 40)
                radius: height / 2
                color: Ink.tint(0.92)
                border.width: 1
                border.color: Ink.wash(0.1)
                Text {
                    id: bannerText
                    anchors.centerIn: parent
                    width: Math.min(implicitWidth, parent.width - 32)
                    elide: Text.ElideRight
                    text: trashBanner.days > 0
                        ? qsTr("Items are deleted after %1 days. Emptying the Trash erases them all now; you can’t undo it.").arg(trashBanner.days)
                        : qsTr("Emptying the Trash erases everything in it permanently; you can’t undo it.")
                    color: Ink.wash(0.75)
                    font.pixelSize: 12
                }
            }
            Rectangle {
                id: emptyButton
                readonly property bool on: folder.count > 0
                height: parent.height
                width: emptyLabel.implicitWidth + 32
                radius: height / 2
                color: !on ? Ink.tint(0.92) : emptyTap.pressed ? Qt.darker(Ink.accent, 1.2) : Ink.accent
                border.width: on ? 0 : 1
                border.color: Ink.wash(0.1)
                Text {
                    id: emptyLabel
                    anchors.centerIn: parent
                    text: qsTr("Empty Trash")
                    color: emptyButton.on ? "white" : Ink.wash(0.35)
                    font.pixelSize: 12
                    font.weight: Font.Medium
                }
                TapHandler { id: emptyTap; enabled: emptyButton.on; onTapped: window.confirmEmptyTrash() }
            }
        }
        Item {
            id: views
            anchors.top: tabBar.bottom
            anchors.topMargin: trashBanner.visible ? trashBanner.height + 14 : 0
            anchors.bottom: footer.top
            width: parent.width
            visible: !window.atLocalDrop
            focus: true

            // Dropping on empty space puts files in this folder.
            FolderDrop { anchors.fill: parent; target: folder.url }
            IconGrid {
                id: iconView
                anchors.fill: parent
                folderModel: folder
                anchors.leftMargin: 8
                anchors.rightMargin: 8
                visible: window.viewMode === "icon"
                model: visible ? folder : null
                selection: selection
                onActivated: row => window.activate(row)
                onContextMenu: (row, at) => window.menuAt(row, mapToItem(window.contentItem, at.x, at.y))
            }
            ListTable {
                anchors.fill: parent
                visible: window.viewMode === "list"
                model: folder
                selection: selection
                onActivated: row => window.activate(row)
                onContextMenu: (row, at) => window.menuAt(row, mapToItem(window.contentItem, at.x, at.y))
            }
            ColumnBrowser {
                id: columns
                anchors.fill: parent
                visible: window.viewMode === "column"
                rootUrl: folder.url
                onActivated: (url, isDir) => host.open(url)
                onContextMenu: (items, at) => contextMenu.popupFor(items, mapToItem(window.contentItem, at.x, at.y))
            }
            GalleryView {
                anchors.fill: parent
                visible: window.viewMode === "gallery"
                model: folder
                selection: selection
                onActivated: row => window.activate(row)
                onContextMenu: (row, at) => window.menuAt(row, mapToItem(window.contentItem, at.x, at.y))
            }
            Text {
                anchors.centerIn: parent
                visible: folder.count === 0 && !folder.loading
                text: toolbar.searchText ? qsTr("No Results") : ""
                color: Ink.wash(0.4)
                font.pixelSize: 15
            }

            Keys.onPressed: event => {
                const ctrl = event.modifiers & Qt.ControlModifier;
                const shift = event.modifiers & Qt.ShiftModifier;
                const alt = event.modifiers & Qt.AltModifier;
                const name = window.keyAction(event.key, ctrl, shift, alt, event.modifiers & Qt.MetaModifier);
                if (name) { window.perform(name); event.accepted = true; return; }
                if (event.key === Qt.Key_Space) { window.perform("quickLook"); event.accepted = true; }
                else if (event.key === Qt.Key_Return && !ctrl && window.selectedItems().length === 1) { renameDialog.start(window.selectedItems()[0]); event.accepted = true; }
                else if (window.viewMode !== "column" && !ctrl && [Qt.Key_Left, Qt.Key_Right, Qt.Key_Up, Qt.Key_Down].indexOf(event.key) >= 0) {
                    if (window.viewMode === "list" && (event.key === Qt.Key_Left || event.key === Qt.Key_Right)) return;
                    const across = window.viewMode === "icon" ? Math.max(1, Math.floor(iconView.width / iconView.cellWidth)) : 1;
                    const step = event.key === Qt.Key_Left ? -1 : event.key === Qt.Key_Right ? 1
                        : window.viewMode === "gallery" ? (event.key === Qt.Key_Up ? -1 : 1)
                        : (event.key === Qt.Key_Up ? -across : across);
                    window.moveSelection(step, shift);
                    event.accepted = true;
                }
            }
        }

        // Path bar and status bar.
        Item {
            id: footer
            anchors.bottom: parent.bottom
            width: parent.width
            height: (window.showPathBar ? 26 : 0) + 24
            Rectangle { width: parent.width; height: 1; color: Ink.wash(0.07) }
            Row {
                visible: window.showPathBar && !window.atLocalDrop
                x: 14
                height: 26
                spacing: 2
                Repeater {
                    model: host.pathParts(folder.url)
                    delegate: Row {
                        required property var modelData
                        required property int index
                        y: (26 - height) / 2
                        spacing: 4
                        Text {
                            visible: parent.index > 0
                            text: "›"
                            color: Ink.wash(0.4)
                            font.pixelSize: 13
                            anchors.verticalCenter: parent.verticalCenter
                        }
                        Kirigami.Icon {
                            width: 14; height: 14
                            anchors.verticalCenter: parent.verticalCenter
                            source: parent.index === 0 ? "drive-harddisk" : "folder"
                        }
                        Text {
                            text: parent.modelData.name
                            color: Ink.wash(0.7)
                            font.pixelSize: 12
                            anchors.verticalCenter: parent.verticalCenter
                            TapHandler { onDoubleTapped: window.go(parent.parent.modelData.url) }
                        }
                    }
                }
            }
            Text {
                anchors.horizontalCenter: parent.horizontalCenter
                anchors.bottom: parent.bottom
                anchors.bottomMargin: 5
                text: window.atLocalDrop ? ""
                    : selection.count > 0
                    ? qsTr("%1 of %2 selected").arg(selection.count).arg(folder.count)
                    : host.itemsAvailable(folder.url, folder.count)
                color: Ink.wash(0.5)
                font.pixelSize: 11
            }
        }
    }

    // ---- Menus ------------------------------------------------------------------
    // ---- KDE's file actions as real (nested) submenus -----------------------------
    // Groups Pantry already offers itself (Share, Compress, …) are left out.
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

    // ---- The Pantry right-click menus (macOS 26 order) -------------------------------
    QtObject {
        id: contextMenu
        // The items the menu acts on; empty for the folder's background.
        property var items: []
        readonly property var urls: items.map(i => i.url)
        readonly property bool oneFolder: items.length === 1 && items[0].isDir
        readonly property bool anyFile: items.some(i => !i.isDir)
        property var apps: []
        function popupFor(list, at) {
            items = list;
            // The Trash: its own short menu on items; none on the background
            // (Empty is on the Trash's banner) (2026-12-30).
            if (window.inTrash) {
                if (list.length) { if (at) trashItemMenu.popup(at.x, at.y); else trashItemMenu.popup(); }
                return;
            }
            const targets = list.length ? list.map(i => i.url) : [folder.url];
            const plugins = host.fileActions(targets, "plugins");
            const services = host.fileActions(targets, "services");
            if (list.length) {
                apps = list.length === 1 && !list[0].isDir ? host.openWithApps(list[0].mimeType) : [];
                window.refillActions(itemQuickActions, plugins);
                window.refillActions(itemServices, services);
                // Right-clicks open at the pointer, like macOS; the toolbar's
                // Action button passes a point under itself.
                if (at) itemMenu.popup(at.x, at.y); else itemMenu.popup();
            } else {
                window.refillActions(folderQuickActions, plugins);
                window.refillActions(folderServices, services);
                if (at) folderMenu.popup(at.x, at.y); else folderMenu.popup();
            }
        }
    }

    PantryMenu {
        id: itemMenu
        PantryMenuItem { visible: !contextMenu.oneFolder; text: qsTr("Open"); icon.name: "document-open"; onTriggered: contextMenu.items.forEach(i => window.openItem(i)) }
        PantryMenuItem { visible: contextMenu.oneFolder; text: qsTr("Open in New Tab"); icon.name: "tab-new"; onTriggered: window.newTab(contextMenu.items[0].url) }
        PantryMenu {
            id: openWith
            title: qsTr("Open With")
            Instantiator {
                model: contextMenu.apps
                delegate: PantryMenuItem {
                    required property var modelData
                    required property int index
                    text: index === 0 ? qsTr("%1 (default)").arg(modelData.name) : modelData.name
                    icon.name: modelData.icon
                    onTriggered: host.openWithApp(contextMenu.urls, modelData.id)
                }
                onObjectAdded: (index, object) => openWith.insertItem(index, object)
                onObjectRemoved: (index, object) => openWith.removeItem(object)
            }
            PantrySeparator {}
            PantryMenuItem { text: qsTr("Other…"); onTriggered: host.chooseApp(contextMenu.urls) }
        }
        PantrySeparator {}
        PantryMenuItem { text: qsTr("Move to Trash"); icon.name: "user-trash-symbolic"; onTriggered: host.trash(contextMenu.urls) }
        PantrySeparator {}
        PantryMenuItem { text: qsTr("Get Info"); icon.name: "help-about-symbolic"; onTriggered: window.getInfo(contextMenu.items) }
        // KDE's full Properties dialog (permissions, owner, checksums), as in Dolphin.
        PantryMenuItem { text: qsTr("Properties…"); icon.name: "document-properties-symbolic"; onTriggered: host.showProperties(contextMenu.urls) }
        PantryMenuItem { text: qsTr("Rename"); icon.name: "edit-rename-symbolic"; enabled: contextMenu.items.length === 1; onTriggered: renameDialog.start(contextMenu.items[0]) }
        PantryMenuItem {
            text: contextMenu.items.length === 1 ? qsTr("Compress “%1”").arg(contextMenu.items[0].name) : qsTr("Compress %1 Items").arg(contextMenu.items.length)
            icon.name: "archive-insert-symbolic"
            onTriggered: host.compress(contextMenu.urls)
        }
        PantryMenuItem { text: qsTr("Duplicate"); icon.name: "edit-copy-symbolic"; onTriggered: host.duplicate(contextMenu.urls) }
        PantryMenuItem { text: qsTr("Make Alias"); icon.name: "insert-link-symbolic"; onTriggered: host.makeAlias(contextMenu.urls) }
        PantryMenuItem { text: qsTr("Quick Look"); icon.name: "view-visible-symbolic"; onTriggered: quickLook.toggle(contextMenu.items[0]) }
        PantryMenuItem { visible: contextMenu.oneFolder; text: qsTr("Open in Terminal"); icon.name: "utilities-terminal-symbolic"; onTriggered: host.openTerminal(contextMenu.items[0].url) }
        PantrySeparator {}
        PantryMenuItem { text: qsTr("Cut"); icon.name: "edit-cut-symbolic"; onTriggered: host.copyToClipboard(contextMenu.urls, true) }
        PantryMenuItem { text: qsTr("Copy"); icon.name: "edit-copy-symbolic"; onTriggered: host.copyToClipboard(contextMenu.urls, false) }
        PantryMenuItem {
            text: contextMenu.items.length === 1 ? qsTr("Copy “%1” as Pathname").arg(contextMenu.items[0].name) : qsTr("Copy %1 Items as Pathnames").arg(contextMenu.items.length)
            icon.name: "edit-copy-path-symbolic"
            onTriggered: host.copyPaths(contextMenu.urls)
        }
        PantryMenuItem { text: qsTr("Send with LocalDrop…"); icon.name: "qrc:/qml/icons/localdrop.svg"; enabled: contextMenu.items.length > 0; onTriggered: window.shareWithLocalDrop(contextMenu.items) }
        PantryMenuItem { text: qsTr("Share…"); icon.name: "emblem-shared-symbolic"; onTriggered: shareSheet.openFor(contextMenu.items) }
        PantrySeparator {}
        // macOS's colour tags (plain items: a menu row would swallow the click).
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
                        readonly property bool on: contextMenu.items.length > 0 && contextMenu.items.every(i => host.tags(i.url).indexOf(modelData) >= 0)
                        width: 15; height: 15; radius: 7.5
                        color: tagDots.swatches[modelData]
                        border.width: on || dotMouse.containsMouse ? 2 : 0
                        border.color: "#ffffff"
                        MouseArea {
                            id: dotMouse
                            anchors.fill: parent
                            anchors.margins: -3
                            hoverEnabled: true
                            onClicked: { host.toggleTag(contextMenu.urls, parent.modelData); itemMenu.close(); }
                        }
                    }
                }
            }
        }
        PantryMenuItem {
            // macOS 26: a folder's colour and an emoji or symbol on it.
            visible: contextMenu.items.length > 0 && contextMenu.items.every(i => i.isDir && String(i.url).startsWith("file:"))
            text: qsTr("Customize Folder…")
            icon.name: "tag-symbolic"
            onTriggered: customizeFolder.openFor(contextMenu.items, Qt.point(itemMenu.x + itemMenu.width / 2, itemMenu.y))
        }
        PantryMenuItem { text: qsTr("Tags…"); icon.name: "tag-symbolic"; onTriggered: window.getInfo(contextMenu.items) }
        PantrySeparator {}
        PantryMenu { id: itemQuickActions; title: qsTr("Quick Actions"); property var created: [] }
        PantrySeparator {}
        PantryMenu { id: itemServices; title: qsTr("Services"); property var created: [] }
    }

    PantryMenu {
        id: trashItemMenu
        PantryMenuItem { text: qsTr("Put Back"); icon.name: "edit-undo-symbolic"; onTriggered: host.putBack(contextMenu.urls) }
        PantryMenuItem { text: qsTr("Delete Immediately…"); icon.name: "edit-delete-symbolic"; onTriggered: deleteNowDialog.ask(contextMenu.items) }
        PantrySeparator {}
        PantryMenuItem { text: qsTr("Cut"); icon.name: "edit-cut-symbolic"; onTriggered: host.copyToClipboard(contextMenu.urls, true) }
        PantryMenuItem { text: qsTr("Copy"); icon.name: "edit-copy-symbolic"; onTriggered: host.copyToClipboard(contextMenu.urls, false) }
    }

    PantryMenu {
        id: folderMenu
        PantryMenuItem { visible: String(folder.url).startsWith("trash:"); text: qsTr("Empty Trash…"); icon.name: "trash-empty-symbolic"; onTriggered: window.confirmEmptyTrash() }
        PantryMenuItem { visible: !String(folder.url).startsWith("trash:"); text: qsTr("New Folder"); icon.name: "folder-new-symbolic"; onTriggered: host.newFolder(folder.url, qsTr("untitled folder")) }
        PantrySeparator {}
        PantryMenuItem { text: qsTr("Get Info"); icon.name: "help-about-symbolic"; onTriggered: window.getInfo([folder.selfItem()]) }
        PantryMenuItem { text: qsTr("Properties…"); icon.name: "document-properties-symbolic"; onTriggered: host.showProperties([folder.url]) }
        PantryMenuItem { visible: String(folder.url).startsWith("file:"); text: qsTr("Open in Terminal"); icon.name: "utilities-terminal-symbolic"; onTriggered: host.openTerminal(folder.url) }
        PantrySeparator {}
        PantryMenuItem { text: qsTr("Paste Item"); icon.name: "edit-paste-symbolic"; onTriggered: host.paste(folder.url) }
        PantrySeparator {}
        PantryMenu {
            title: qsTr("Sort By")
            Repeater {
                model: [{ key: "name", text: qsTr("Name") }, { key: "kind", text: qsTr("Kind") },
                        { key: "modified", text: qsTr("Date Modified") }, { key: "size", text: qsTr("Size") }]
                delegate: PantryMenuItem {
                    required property var modelData
                    text: modelData.text
                    checkable: true
                    checked: folder.sortKey === modelData.key
                    onTriggered: { folder.sortKey = modelData.key; folder.descending = modelData.key === "modified" || modelData.key === "size"; }
                }
            }
        }
        PantryMenuItem { text: window.showPathBar ? qsTr("Hide Path Bar") : qsTr("Show Path Bar"); onTriggered: window.showPathBar = !window.showPathBar }
        PantryMenuItem { text: folder.showHidden ? qsTr("Hide Hidden Files") : qsTr("Show Hidden Files"); onTriggered: folder.showHidden = !folder.showHidden }
        PantrySeparator {}
        PantryMenu { id: folderQuickActions; title: qsTr("Quick Actions"); property var created: [] }
        PantrySeparator {}
        PantryMenu { id: folderServices; title: qsTr("Services"); property var created: [] }
    }

    // Share…: KDE's share targets (KDE Connect, email, Bluetooth, …).
    QQC2.Popup {
        id: shareSheet
        property var shareItems: []
        function openFor(list) { shareItems = list; open(); }
        anchors.centerIn: parent
        width: 360
        height: 380
        modal: true
        padding: 12
        background: Rectangle { radius: 16; color: Ink.raised; border.color: Ink.wash(0.12) }
        contentItem: Loader {
            active: shareSheet.opened
            sourceComponent: Component {
                Purpose.AlternativesView {
                    pluginType: "Export"
                    inputData: ({
                        urls: shareSheet.shareItems.map(i => String(i.url)),
                        mimeType: shareSheet.shareItems.length === 1 ? shareSheet.shareItems[0].mimeType : "*/*",
                    })
                    onFinished: shareSheet.close()
                }
            }
        }
    }

    TagDots { id: tagDots; visible: false }
    CustomizeFolder { id: customizeFolder }
    Connections {
        target: host
        function onTagsChanged() {
            folder.tagsTouched();
            // Viewing a tag: look again, so newly tagged or untagged files show.
            const m = String(folder.url).match(/\/mangoos\/tags\/([^/]+)$/);
            if (m) { const url = host.tagFolder(decodeURIComponent(m[1])); folder.url = ""; folder.url = url; }
        }
    }

    // ---- Actions: shared by the menu bar and the keyboard ---------------------
    // (A shortcut may reach both; the second arrival within 200 ms is dropped.)
    property string lastAction
    property real lastActionAt: 0
    function keyAction(key, ctrl, shift, alt, meta) {
        if (!ctrl) return "";
        if (meta) return ({ [Qt.Key_N]: "newFolderWith", [Qt.Key_A]: "makeAlias" })[key] ?? "";
        if (shift) return ({ [Qt.Key_N]: "newFolder", [Qt.Key_D]: "goDesktop", [Qt.Key_H]: "goHome", [Qt.Key_O]: "goDocuments",
                             [Qt.Key_F]: "goRecents", [Qt.Key_K]: "goNetwork", [Qt.Key_C]: "goComputer", [Qt.Key_G]: "goToFolder",
                             [Qt.Key_Period]: "toggleHidden", [Qt.Key_Greater]: "toggleHidden", [Qt.Key_Backspace]: "emptyTrash" })[key] ?? "";
        if (alt) return ({ [Qt.Key_L]: "goDownloads", [Qt.Key_P]: "togglePathBar" })[key] ?? "";
        return ({ [Qt.Key_A]: "selectAll", [Qt.Key_Z]: "undo", [Qt.Key_I]: "getInfo", [Qt.Key_T]: "newTab", [Qt.Key_W]: "closeTab",
                  [Qt.Key_N]: "newWindow", [Qt.Key_Tab]: "nextTab", [Qt.Key_Up]: "up", [Qt.Key_Down]: "open", [Qt.Key_O]: "open",
                  [Qt.Key_BracketLeft]: "back", [Qt.Key_BracketRight]: "forward", [Qt.Key_Backspace]: "trash",
                  [Qt.Key_C]: "copy", [Qt.Key_X]: "cut", [Qt.Key_V]: "paste", [Qt.Key_D]: "duplicate",
                  [Qt.Key_1]: "viewIcon", [Qt.Key_2]: "viewList", [Qt.Key_3]: "viewColumn", [Qt.Key_4]: "viewGallery",
                  [Qt.Key_F]: "find", [Qt.Key_Y]: "quickLook", [Qt.Key_Comma]: "settings", [Qt.Key_M]: "minimize",
                  [Qt.Key_R]: "enclosing" })[key] ?? "";
    }
    function goPlace(path) { go("file://" + path); }
    function perform(name) {
        const now = Date.now();
        if (name === lastAction && now - lastActionAt < 200) return;
        lastAction = name; lastActionAt = now;
        const items = selectedItems(), urls = items.map(i => i.url);
        switch (name) {
        case "selectAll": selection.all(folder.count); break;
        case "undo": host.undo(); break;
        case "getInfo": getInfo(items.length ? items : [folder.selfItem()]); break;
        case "newTab": newTab(folder.url); break;
        case "closeTab": closeTab(currentTab); break;
        case "nextTab": showTab((currentTab + 1) % tabs.length); break;
        case "newWindow": host.newWindow(""); break;
        case "up": { const up = host.parentUrl(folder.url); if (String(up)) go(up); break; }
        case "open": items.forEach(i => openItem(i)); break;
        case "back": back(); break;
        case "forward": forward(); break;
        case "trash": host.trash(urls); break;
        case "copy": host.copyToClipboard(urls, false); break;
        case "cut": host.copyToClipboard(urls, true); break;
        case "paste": host.paste(folder.url); break;
        case "duplicate": host.duplicate(urls); break;
        case "makeAlias": host.makeAlias(urls); break;
        case "compress": host.compress(urls); break;
        case "newFolderWith": host.newFolderWith(folder.url, urls); break;
        case "openWith": if (urls.length) host.chooseApp(urls); break;
        case "share": if (items.length) shareSheet.openFor(items); break;
        case "enclosing": if (items.length) { const up = host.parentUrl(items[0].url); if (String(up)) go(up); } break;
        case "rename": if (items.length === 1) renameDialog.start(items[0]); break;
        case "newFolder": host.newFolder(folder.url, qsTr("untitled folder")); break;
        case "viewIcon": viewMode = "icon"; break;
        case "viewList": viewMode = "list"; break;
        case "viewColumn": viewMode = "column"; break;
        case "viewGallery": viewMode = "gallery"; break;
        case "togglePathBar": showPathBar = !showPathBar; break;
        case "toggleHidden": folder.showHidden = !folder.showHidden; break;
        case "find": toolbar.forceActiveFocus(); break;
        case "quickLook": if (items.length || quickLook.visible) quickLook.toggle(items[0]); break;
        case "settings": settingsWindow.show(); settingsWindow.requestActivate(); break;
        case "minimize": showMinimized(); break;
        case "zoom": visibility === Window.Maximized ? showNormal() : showMaximized(); break;
        case "emptyTrash": confirmEmptyTrash(); break;
        case "goHome": go(host.home); break;
        case "goDesktop": goPlace(host.standardPath("desktop")); break;
        case "goDocuments": goPlace(host.standardPath("documents")); break;
        case "goDownloads": goPlace(host.standardPath("downloads")); break;
        case "goRecents": go("recentdocuments:/"); break;
        case "goNetwork": go("remote:/"); break;
        case "goComputer": go(host.macintoshHD()); break;
        case "goToFolder": goToFolder.open(); break;
        }
    }
    function confirmEmptyTrash() {
        if (host.setting("WarnEmptyTrash", true)) emptyTrashDialog.open();
        else host.emptyTrash();
    }

    PantrySettings { id: settingsWindow; transientParent: window }

    // ---- The menu bar (shown in the macOS menu bar at the top) -------------------
    component Act: Platform.MenuItem {
        property string action
        onTriggered: window.perform(action)
    }
    Platform.MenuBar {
        Platform.Menu {
            title: qsTr("Pantry")
            Act { text: qsTr("About Pantry"); action: "about" }
            Platform.MenuSeparator {}
            Act { text: qsTr("Settings…"); shortcut: "Ctrl+,"; action: "settings" }
            Platform.MenuSeparator {}
            Act { text: qsTr("Empty Trash…"); shortcut: "Ctrl+Shift+Backspace"; action: "emptyTrash" }
        }
        Platform.Menu {
            title: qsTr("File")
            Act { text: qsTr("New Pantry Window"); icon.name: "window-new"; shortcut: "Ctrl+N"; action: "newWindow" }
            Act { text: qsTr("New Folder"); icon.name: "folder-new"; shortcut: "Ctrl+Shift+N"; action: "newFolder" }
            Act { text: qsTr("New Folder with Selection"); shortcut: "Ctrl+Meta+N"; action: "newFolderWith"; enabled: window.selectedItems().length > 0 }
            Act { text: qsTr("New Tab"); icon.name: "tab-new"; shortcut: "Ctrl+T"; action: "newTab" }
            Act { text: qsTr("Open"); icon.name: "document-open"; shortcut: "Ctrl+O"; action: "open" }
            Act { text: qsTr("Open With…"); action: "openWith" }
            Act { text: qsTr("Close Window"); icon.name: "window-close"; shortcut: "Ctrl+W"; action: "closeTab" }
            Platform.MenuSeparator {}
            Act { text: qsTr("Get Info"); icon.name: "help-about"; shortcut: "Ctrl+I"; action: "getInfo" }
            Act { text: qsTr("Rename"); icon.name: "edit-rename"; action: "rename" }
            Act { text: qsTr("Compress"); icon.name: "archive-insert"; action: "compress" }
            Act { text: qsTr("Duplicate"); icon.name: "edit-copy"; shortcut: "Ctrl+D"; action: "duplicate" }
            Act { text: qsTr("Make Alias"); icon.name: "insert-link"; shortcut: "Ctrl+Meta+A"; action: "makeAlias" }
            Act { text: qsTr("Quick Look"); icon.name: "view-visible"; shortcut: "Ctrl+Y"; action: "quickLook" }
            Platform.MenuSeparator {}
            Act { text: qsTr("Share…"); icon.name: "document-share"; action: "share" }
            Platform.MenuSeparator {}
            Act { text: qsTr("Show in Enclosing Folder"); icon.name: "folder-open"; shortcut: "Ctrl+R"; action: "enclosing" }
            Platform.MenuSeparator {}
            Act { text: qsTr("Move to Trash"); icon.name: "user-trash"; shortcut: "Ctrl+Backspace"; action: "trash" }
            Act { text: qsTr("Eject"); icon.name: "media-eject"; shortcut: "Ctrl+E"; action: "eject"; enabled: false }
            Platform.MenuSeparator {}
            Platform.Menu {
                id: tagsMenu
                title: qsTr("Tags")
                icon.name: "tag"
                Instantiator {
                    model: ["Red", "Orange", "Yellow", "Green", "Blue", "Purple", "Gray"]
                    delegate: Platform.MenuItem {
                        required property string modelData
                        text: qsTr(modelData)
                        onTriggered: host.toggleTag(window.selectedUrls(), modelData)
                    }
                    onObjectAdded: (index, object) => tagsMenu.insertItem(index, object)
                    onObjectRemoved: (index, object) => tagsMenu.removeItem(object)
                }
            }
            Platform.MenuSeparator {}
            Act { text: qsTr("Find"); icon.name: "search"; shortcut: "Ctrl+F"; action: "find" }
        }
        Platform.Menu {
            title: qsTr("Edit")
            Act { text: host.canUndo() ? host.undoText() : qsTr("Undo"); shortcut: "Ctrl+Z"; action: "undo" }
            Platform.MenuSeparator {}
            Act { text: qsTr("Cut"); shortcut: "Ctrl+X"; action: "cut" }
            Act { text: qsTr("Copy"); shortcut: "Ctrl+C"; action: "copy" }
            Act { text: qsTr("Paste"); shortcut: "Ctrl+V"; action: "paste" }
            Act { text: qsTr("Select All"); shortcut: "Ctrl+A"; action: "selectAll" }
        }
        Platform.Menu {
            title: qsTr("View")
            Act { text: qsTr("as Icons"); shortcut: "Ctrl+1"; checkable: true; checked: window.viewMode === "icon"; action: "viewIcon" }
            Act { text: qsTr("as List"); shortcut: "Ctrl+2"; checkable: true; checked: window.viewMode === "list"; action: "viewList" }
            Act { text: qsTr("as Columns"); shortcut: "Ctrl+3"; checkable: true; checked: window.viewMode === "column"; action: "viewColumn" }
            Act { text: qsTr("as Gallery"); shortcut: "Ctrl+4"; checkable: true; checked: window.viewMode === "gallery"; action: "viewGallery" }
            Platform.MenuSeparator {}
            Act { text: window.showPathBar ? qsTr("Hide Path Bar") : qsTr("Show Path Bar"); shortcut: "Ctrl+Alt+P"; action: "togglePathBar" }
            Act { text: folder.showHidden ? qsTr("Hide Hidden Files") : qsTr("Show Hidden Files"); shortcut: "Ctrl+Shift+."; action: "toggleHidden" }
        }
        Platform.Menu {
            title: qsTr("Go")
            Act { text: qsTr("Back"); shortcut: "Ctrl+["; action: "back" }
            Act { text: qsTr("Forward"); shortcut: "Ctrl+]"; action: "forward" }
            Act { text: qsTr("Enclosing Folder"); shortcut: "Ctrl+Up"; action: "up" }
            Platform.MenuSeparator {}
            Act { text: qsTr("Recents"); shortcut: "Ctrl+Shift+F"; action: "goRecents" }
            Act { text: qsTr("Documents"); shortcut: "Ctrl+Shift+O"; action: "goDocuments" }
            Act { text: qsTr("Desktop"); shortcut: "Ctrl+Shift+D"; action: "goDesktop" }
            Act { text: qsTr("Downloads"); shortcut: "Ctrl+Alt+L"; action: "goDownloads" }
            Act { text: qsTr("Home"); shortcut: "Ctrl+Shift+H"; action: "goHome" }
            Act { text: qsTr("Computer"); shortcut: "Ctrl+Shift+C"; action: "goComputer" }
            Act { text: qsTr("Network"); shortcut: "Ctrl+Shift+K"; action: "goNetwork" }
            Platform.MenuSeparator {}
            Act { text: qsTr("Go to Folder…"); shortcut: "Ctrl+Shift+G"; action: "goToFolder" }
        }
        Platform.Menu {
            title: qsTr("Window")
            Act { text: qsTr("Minimize"); shortcut: "Ctrl+M"; action: "minimize" }
            Act { text: qsTr("Zoom"); action: "zoom" }
        }
    }

    QQC2.Dialog {
        id: emptyTrashDialog
        anchors.centerIn: parent
        modal: true
        title: qsTr("Are you sure you want to permanently erase the items in the Trash?")
        QQC2.Label { text: qsTr("You can’t undo this action."); color: Ink.text }
        standardButtons: QQC2.Dialog.Cancel
        footer: QQC2.DialogButtonBox {
            QQC2.Button { text: qsTr("Cancel"); QQC2.DialogButtonBox.buttonRole: QQC2.DialogButtonBox.RejectRole }
            QQC2.Button { text: qsTr("Empty Trash"); QQC2.DialogButtonBox.buttonRole: QQC2.DialogButtonBox.AcceptRole }
        }
        onAccepted: host.emptyTrash()
    }
    QQC2.Dialog {
        id: deleteNowDialog
        property var urls: []
        function ask(items) {
            urls = items.map(i => i.url);
            title = items.length === 1 ? qsTr("Are you sure you want to delete “%1”?").arg(items[0].name)
                                       : qsTr("Are you sure you want to delete these %1 items?").arg(items.length);
            open();
        }
        anchors.centerIn: parent
        modal: true
        QQC2.Label { text: qsTr("This item will be deleted immediately. You can’t undo this action."); color: Ink.text }
        footer: QQC2.DialogButtonBox {
            QQC2.Button { text: qsTr("Cancel"); QQC2.DialogButtonBox.buttonRole: QQC2.DialogButtonBox.RejectRole }
            QQC2.Button { text: qsTr("Delete"); QQC2.DialogButtonBox.buttonRole: QQC2.DialogButtonBox.AcceptRole }
        }
        onAccepted: host.deleteImmediately(urls)
    }
    QQC2.Dialog {
        id: goToFolder
        anchors.centerIn: parent
        modal: true
        width: 420
        title: qsTr("Go to Folder")
        QQC2.TextField {
            id: goField
            anchors.left: parent.left
            anchors.right: parent.right
            placeholderText: "~/Documents"
            onAccepted: goToFolder.accept()
        }
        onOpened: { goField.text = ""; goField.forceActiveFocus(); }
        onAccepted: {
            const path = goField.text.trim().replace(/^~/, host.standardPath("home"));
            if (path) window.go(path.indexOf(":/") > 0 ? path : "file://" + path);
        }
    }
    // Renaming that changes the extension asks first (Pantry Settings > Advanced).
    QQC2.Dialog {
        id: extensionDialog
        property url target
        property string newName
        property string oldExt
        property string newExt
        anchors.centerIn: parent
        modal: true
        title: qsTr("Are you sure you want to change the extension from “.%1” to “.%2”?").arg(oldExt).arg(newExt)
        QQC2.Label { text: qsTr("If you make this change, your document may open in a different application."); color: Ink.text; wrapMode: Text.Wrap; width: 360 }
        footer: QQC2.DialogButtonBox {
            QQC2.Button { text: qsTr("Keep “.%1”").arg(extensionDialog.oldExt); QQC2.DialogButtonBox.buttonRole: QQC2.DialogButtonBox.RejectRole }
            QQC2.Button { text: qsTr("Use “.%1”").arg(extensionDialog.newExt); QQC2.DialogButtonBox.buttonRole: QQC2.DialogButtonBox.AcceptRole }
        }
        onAccepted: host.rename(target, newName)
    }
    function renameTo(item, name) {
        const ext = n => n.lastIndexOf(".") > 0 ? n.slice(n.lastIndexOf(".") + 1) : "";
        const oldName = item.fileName || item.name;
        if (!item.isDir && host.setting("WarnExtension", true) && ext(oldName) && ext(name) !== ext(oldName)) {
            extensionDialog.target = item.url;
            extensionDialog.newName = name;
            extensionDialog.oldExt = ext(oldName);
            extensionDialog.newExt = ext(name) || qsTr("(none)");
            extensionDialog.open();
            return;
        }
        host.rename(item.url, name);
    }

    // Get Info: one window per item.
    Component { id: infoWindow; InfoWindow {} }
    function getInfo(items) { for (const item of items) app.keep(infoWindow.createObject(null, { item: item })); }

    QQC2.Menu {
        id: sortMenu
        Repeater {
            model: [{ key: "name", text: qsTr("Name") }, { key: "kind", text: qsTr("Kind") },
                    { key: "modified", text: qsTr("Date Modified") }, { key: "size", text: qsTr("Size") }]
            delegate: QQC2.MenuItem {
                required property var modelData
                text: modelData.text
                checkable: true
                checked: folder.sortKey === modelData.key
                onTriggered: { folder.sortKey = modelData.key; folder.descending = modelData.key === "modified" || modelData.key === "size"; }
            }
        }
    }

    // Rename: Return on a selected item, like macOS.
    QQC2.Popup {
        id: renameDialog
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
            onAccepted: { renameDialog.close(); window.renameTo(renameDialog.item, text); }
            Keys.onEscapePressed: renameDialog.close()
        }
    }

    QuickLook {
        id: quickLook
        transientParent: window
        onStep: delta => window.moveSelection(delta, false)
    }

    // ---- Resizing from the edges -----------------------------------------------
    Repeater {
        model: [
            { edges: Qt.LeftEdge, x: 0, y: 8, w: 6, h: -16, cursor: Qt.SizeHorCursor },
            { edges: Qt.RightEdge, x: -6, y: 8, w: 6, h: -16, cursor: Qt.SizeHorCursor },
            { edges: Qt.BottomEdge, x: 8, y: -6, w: -16, h: 6, cursor: Qt.SizeVerCursor },
            { edges: Qt.TopEdge, x: 8, y: 0, w: -16, h: 4, cursor: Qt.SizeVerCursor },
            { edges: Qt.BottomEdge | Qt.RightEdge, x: -12, y: -12, w: 12, h: 12, cursor: Qt.SizeFDiagCursor },
            { edges: Qt.BottomEdge | Qt.LeftEdge, x: 0, y: -12, w: 12, h: 12, cursor: Qt.SizeBDiagCursor },
        ]
        delegate: MouseArea {
            required property var modelData
            x: modelData.x < 0 ? window.width + modelData.x : modelData.x
            y: modelData.y < 0 ? window.height + modelData.y : modelData.y
            width: modelData.w <= 0 ? window.width + modelData.w : modelData.w
            height: modelData.h <= 0 ? window.height + modelData.h : modelData.h
            cursorShape: modelData.cursor
            onPressed: window.startSystemResize(modelData.edges)
        }
    }
}
