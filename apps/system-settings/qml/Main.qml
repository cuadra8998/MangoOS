// SPDX-License-Identifier: GPL-3.0-or-later
// MangoOS System Settings, shaped like macOS Tahoe's window (and Pantry's):
// one rounded, frameless window; a floating glass sidebar with the traffic
// lights, a search pill and the sections; back/forward in a glass capsule
// beside the page title; the page below. Pages are MangoOS's own (QML in
// this app), KDE settings pages embedded in place, or classic KDE pages
// opened in their own window.
import QtQuick
import org.kde.ksvg as KSvg
import QtQuick.Shapes as Shapes
import QtQuick.Controls as QQC2
import QtQuick.Layouts
import QtQuick.Window
import org.kde.kirigami as Kirigami
import org.kde.mac.tahoe.launcher as Native

Kirigami.AbstractApplicationWindow {
    id: window
    title: currentSection ? currentSection.title : i18n("System Settings")
    // macOS 26's size; as there, the width is fixed and only the height changes.
    width: 723
    height: 625
    minimumWidth: 723
    maximumWidth: 723
    minimumHeight: 480
    // Zoom (the green light, or a double-click on the toolbar) makes the
    // window as tall as the screen allows, and back.
    property int unzoomedHeight: 625
    function zoom() {
        const full = Screen.desktopAvailableHeight - 20;
        if (height < full - 2) { unzoomedHeight = height; y = Math.max(0, Screen.virtualY + 10); height = full; }
        else height = unzoomedHeight;
    }
    visible: true
    flags: Qt.Window | Qt.FramelessWindowHint
    color: "transparent"

    readonly property int radius: visibility === Window.Maximized ? 0 : 18  // inside KWin's 26-point squircle, which gives the final shape
    readonly property int sidebarWidth: 215  // measured off macOS 26
    readonly property bool dark: Kirigami.ColorUtils.brightnessForColor(Kirigami.Theme.backgroundColor) === Kirigami.ColorUtils.Dark
    property alias pageStack: pages

    // kind: "page" = MangoOS QML page, "kcm" = embedded KDE page,
    //       "external" = classic KDE page in its own window,
    //       "tahoe" = Tahoe Liquid KDE settings section (until MangoOS's own page exists)
    readonly property var sections: [
        { header: true, title: "" },
        { id: "wifi", title: i18n("Wi-Fi"), icon: Qt.resolvedUrl("../images/sidebar/wifi.svg"), color: "#1e88f6", kind: "page", target: "WifiPage.qml", fallback: "kcm_mobile_wifi" },
        { id: "bluetooth", title: i18n("Bluetooth"), icon: Qt.resolvedUrl("../images/sidebar/bluetooth.svg"), color: "#1e88f6", kind: "page", target: "BluetoothPage.qml", fallback: "kcm_bluetooth" },
        { id: "network", title: i18n("Network"), icon: Qt.resolvedUrl("../images/sidebar/network.svg"), color: "#1e88f6", kind: "page", target: "NetworkPage.qml", fallback: "kcm_networkmanagement" },
        { id: "vpn", title: i18n("VPN"), icon: Qt.resolvedUrl("../images/sidebar/vpn.svg"), color: "#1e88f6", kind: "page", target: "VpnPage.qml" },
        { id: "battery", title: i18n("Battery"), icon: Qt.resolvedUrl("../images/sidebar/battery.svg"), color: "#34c759", kind: "page", target: "BatteryPage.qml", fallback: "kcm_powerdevilprofilesconfig" },
        { header: true, title: "" },
        { id: "general", title: i18n("General"), icon: Qt.resolvedUrl("../images/sidebar/general.svg"), color: "#8e8e93", kind: "page", target: "GeneralPage.qml" },
        { id: "accessibility", title: i18n("Accessibility"), icon: Qt.resolvedUrl("../images/sidebar/accessibility.svg"), color: "#1e88f6", kind: "page", target: "AccessibilityPage.qml", fallback: "kcm_access" },
        { id: "appearance", title: i18n("Appearance"), icon: Qt.resolvedUrl("../images/sidebar/appearance.svg"), color: "#1c1c1e", kind: "page", target: "AppearancePage.qml" },
        { id: "dock", title: i18n("Desktop & Dock"), icon: Qt.resolvedUrl("../images/sidebar/dock.svg"), color: "#1c1c1e", kind: "page", target: "DockPage.qml" },
        { id: "displays", title: i18n("Displays"), icon: Qt.resolvedUrl("../images/sidebar/displays.svg"), color: "#1e88f6", kind: "page", target: "DisplaysPage.qml", fallback: "kcm_kscreen" },
        { id: "menubar", title: i18n("Menu Bar"), icon: Qt.resolvedUrl("../images/sidebar/menubar.svg"), color: "#1c1c1e", kind: "page", target: "MenuBarPage.qml" },
        { id: "wallpaper", title: i18n("Wallpaper"), icon: Qt.resolvedUrl("../images/sidebar/wallpaper.svg"), color: "#32ade6", kind: "page", target: "WallpaperPage.qml" },
        { header: true, title: "" },
        { id: "notifications", title: i18n("Notifications"), icon: Qt.resolvedUrl("../images/sidebar/notifications.svg"), color: "#ff3b30", kind: "page", target: "NotificationsPage.qml", fallback: "kcm_notifications" },
        { id: "sound", title: i18n("Sound"), icon: Qt.resolvedUrl("../images/sidebar/sound.svg"), color: "#ff2d55", kind: "page", target: "SoundPage.qml", fallback: "kcm_pulseaudio" },
        { id: "focus", title: i18n("Focus"), icon: Qt.resolvedUrl("../images/focus-moon.svg"), color: "#5e5ce6", kind: "page", target: "FocusPage.qml" },
        { header: true, title: "" },
        { id: "lockscreen", title: i18n("Lock Screen"), icon: Qt.resolvedUrl("../images/sidebar/lockscreen.svg"), color: "#1c1c1e", kind: "page", target: "LockScreenPage.qml", fallback: "kcm_screenlocker" },
        { id: "privacy", title: i18n("Privacy & Security"), icon: Qt.resolvedUrl("../images/sidebar/privacy.svg"), color: "#1e88f6", kind: "page", target: "PrivacyPage.qml", fallback: "kcm_app-permissions" },
        // Without a fingerprint reader, macOS's "Login Password" instead (2026-12-30).
        fingerId.available
            ? { id: "fingerid", title: i18n("FingerID & Password"), icon: Qt.resolvedUrl("../images/sidebar/fingerid.svg"), color: "#f2385a", kind: "page", target: "FingerIdPage.qml" }
            : { id: "fingerid", title: i18n("Login Password"), icon: Qt.resolvedUrl("../images/sidebar/password.svg"), color: "#8e8e93", kind: "page", target: "FingerIdPage.qml" },
        { id: "users", title: i18n("Users & Groups"), icon: Qt.resolvedUrl("../images/sidebar/users.svg"), color: "#1e88f6", kind: "page", target: "UsersPage.qml", fallback: "kcm_users" },
        { header: true, title: "" },
        { id: "keyboard", title: i18n("Keyboard"), icon: Qt.resolvedUrl("../images/sidebar/keyboard.svg"), color: "#8e8e93", kind: "page", target: "KeyboardPage.qml", fallback: "kcm_keyboard" },
        { id: "mouse", title: i18n("Mouse"), icon: Qt.resolvedUrl("../images/sidebar/mouse.svg"), color: "#8e8e93", kind: "page", target: "MousePage.qml", fallback: "kcm_mouse" },
        { id: "trackpad", title: i18n("Trackpad"), icon: Qt.resolvedUrl("../images/sidebar/trackpad.svg"), color: "#8e8e93", kind: "page", target: "TrackpadPage.qml", fallback: "kcm_touchpad" },
        { id: "printers", title: i18n("Printers & Scanners"), icon: Qt.resolvedUrl("../images/sidebar/printers.svg"), color: "#8e8e93", kind: "kcm", target: "kcm_printer_manager" },
        { id: "gamecontrollers", title: i18n("Game Controllers"), icon: Qt.resolvedUrl("../images/sidebar/gamecontrollers.svg"), color: "#8e8e93", kind: "kcm", target: "kcm_gamecontroller" },
        { header: true, title: "" },
        { id: "linux", title: i18n("Linux"), icon: Qt.resolvedUrl("../images/linux-penguin.svg"), color: "#1c1c1e", kind: "page", target: "LinuxPage.qml" },
    ]

    // "Sidebar icon size" (Appearance): small, medium or large; Pantry too.
    property string sidebarIconSize: moduleHost.readConfig("mangoosrc", "Appearance", "SidebarIconSize", "medium")
    readonly property int sidebarTile: sidebarIconSize === "small" ? 17 : sidebarIconSize === "large" ? 24 : 20
    // Appearance > Icon & widget style, which the sidebar follows as on macOS:
    // "regular" (colour tiles), "dark", "clear" or "glass" (Tinted: tiles in
    // the accent colour). Read from the icon theme's name.
    property string iconStyle: {
        const theme = moduleHost.readConfig("kdeglobals", "Icons", "Theme", "");
        const m = theme.match(/-Icons-(Glass|Clear|Dark)-/);
        return m ? m[1].toLowerCase() : "regular";
    }
    property var currentSection: null
    property string searchText: ""
    property QtObject currentModule: null

    function select(section) {
        if (!section || section.header)
            return;
        if (section.kind === "external") {
            moduleHost.openExternal(section.target);
            return;
        }
        if (section.kind === "tahoe") {
            moduleHost.launch("sh", ["-c", "PATH=\"$HOME/.local/bin:$PATH\" exec mac-tahoe-settings --section=" + section.target]);
            return;
        }
        currentSection = section;
        currentModule = null;
        forwardSubpage = null;
        pageStack.clear();
        if (section.kind === "page") {
            pageStack.push(Qt.resolvedUrl(section.target), { host: moduleHost });
            return;
        }
        let module = moduleHost.load(section.target);
        if (!module && section.fallback) {
            if (moduleHost.isWidgetModule(section.fallback)) {
                moduleHost.openExternal(section.fallback);
                return;
            }
            module = moduleHost.load(section.fallback);
        }
        if (!module) {
            pageStack.push(Qt.resolvedUrl("MissingPage.qml"),
                           { title: section.title, message: moduleHost.lastError() });
            return;
        }
        currentModule = module;
        pageStack.push(module.mainUi);
        for (let i = 0; i < module.depth - 1; ++i)
            pageStack.push(module.subPage(i));
    }

    // A page inside the current section (General > Software Update): one of
    // ours (a .qml file) or a KDE page, pushed on top with a back button.
    // Back pops a sub-page; Forward reopens the one you came back from.
    property var lastSubpage: null
    property var forwardSubpage: null
    function goBack() {
        if (pageStack.depth > 1) {
            forwardSubpage = lastSubpage;
            pageStack.pop();
        }
    }
    function goForward() {
        if (forwardSubpage)
            openSubpage(forwardSubpage.target, forwardSubpage.title, forwardSubpage.properties);
    }
    // KDE pages that need more room than the window's fixed width: shown on a
    // wider sheet over the window, as macOS shows Keyboard Shortcuts.
    readonly property var widePages: ["kcm_keys", "kcm_kwinxwayland", "kcm_plasmalogin"]
    function openSheet(target, title) {
        const module = moduleHost.load(target);
        if (!module) {
            pageStack.push(Qt.resolvedUrl("MissingPage.qml"), { title: title, message: moduleHost.lastError() });
            return;
        }
        sheetComponent.createObject(window, { module: module, title: title || moduleHost.moduleName(target) });
    }
    Component {
        id: sheetComponent
        Window {
            id: sheet
            property var module
            transientParent: window
            modality: Qt.WindowModal
            flags: Qt.Dialog
            width: 900; height: Math.min(620, window.height + 60)
            minimumWidth: 640; minimumHeight: 420
            color: Kirigami.Theme.backgroundColor
            visible: true
            onClosing: destroy()
            ColumnLayout {
                anchors.fill: parent
                spacing: 0
                QQC2.StackView {
                    id: sheetStack
                    Layout.fillWidth: true
                    Layout.fillHeight: true
                    Component.onCompleted: {
                        push(sheet.module.mainUi);
                        for (let i = 0; i < sheet.module.depth - 1; ++i) push(sheet.module.subPage(i));
                    }
                    Connections {
                        target: sheet.module
                        function onPagePushed(p) { sheetStack.push(p); }
                        function onPageRemoved() { sheetStack.pop(); }
                    }
                }
                // macOS's sheets end with Done at the bottom right.
                RowLayout {
                    Layout.fillWidth: true
                    Layout.margins: 14
                    Item { Layout.fillWidth: true }
                    QQC2.Button {
                        text: i18n("Done")
                        highlighted: true
                        onClicked: { if (sheet.module && sheet.module.save) sheet.module.save(); sheet.close(); }
                    }
                }
            }
        }
    }
    // KDE's own sidebar in a page (Accessibility's categories) is hidden and
    // the page opened on one category: there is no room for two sidebars.
    function focusKcmCategory(root, index) {
        const find = (it) => {
            if (!it) return null;
            for (const c of it.children) {
                if (String(c).startsWith("QQuickListView") && c.count > 1) return c;
                const f = find(c);
                if (f) return f;
            }
            return null;
        };
        const list = find(root);
        if (!list) return;
        list.currentIndex = index;
        const item = list.itemAtIndex(index);
        if (item && item.clicked) item.clicked();
        // The list's scroll view, and the line beside it.
        const scroller = list.parent;
        scroller.visible = false;
        const row = scroller.parent;
        if (row) for (const c of row.children) if (String(c).startsWith("Separator")) c.visible = false;
    }
    function openSubpage(target, title, properties) {
        if (widePages.indexOf(target) >= 0) {
            openSheet(target, title);
            return;
        }
        lastSubpage = { target: target, title: title, properties: properties };
        forwardSubpage = null;
        while (pageStack.depth > 1)
            pageStack.pop();
        if (String(target).endsWith(".qml")) {
            pageStack.push(Qt.resolvedUrl(target), Object.assign({ host: moduleHost }, properties || {}));
            return;
        }
        if (moduleHost.isWidgetModule(target)) {
            moduleHost.openExternal(target);
            return;
        }
        const module = moduleHost.load(target);
        if (!module) {
            pageStack.push(Qt.resolvedUrl("MissingPage.qml"), { title: title, message: moduleHost.lastError() });
            return;
        }
        currentModule = module;
        pageStack.push(module.mainUi);
        if (properties && properties.kcmCategory !== undefined) {
            const ui = module.mainUi, i = properties.kcmCategory;
            Qt.callLater(() => focusKcmCategory(ui, i));
        }
    }

    Connections {
        target: window.currentModule
        function onPagePushed(page) { pageStack.push(page); }
        function onPageRemoved() { pageStack.pop(); }
    }

    // Open a page by our id ("dock"), a KDE page id ("kcm_kscreen", or
    // "kscreen" as KDE also accepts), or any other installed KDE page, which
    // then opens on its own (it has no place in the sidebar).
    // Pages inside General, for links like "general/softwareupdate".
    readonly property var generalPages: ({
        about: "AboutPage.qml", softwareupdate: "SoftwareUpdatePage.qml", storage: "StoragePage.qml",
        datetime: "DateTimePage.qml", language: "kcm_regionandlang", loginitems: "kcm_autostart",
        sharing: "SharingPage.qml", startupdisk: "StartupDiskPage.qml",
    })
    function openPage(wanted) {
        const [top, sub] = String(wanted || "").split("/");
        if (top === "general" && sub && generalPages[sub]) {
            openPage("general");
            openSubpage(generalPages[sub], "");
            return;
        }
        // The menu bar's Cellular Settings…: Network > WWAN.
        if (top === "network" && sub === "wwan") {
            openPage("network");
            Qt.callLater(() => openSubpage("WwanPage.qml", i18n("WWAN"), {}));
            return;
        }
        if (top === "accessibility" && sub === "display") {
            openPage("accessibility");
            Qt.callLater(() => openSubpage("AccessibilityDisplayPage.qml", i18n("Display")));
            return;
        }
        const id = String(wanted || "").replace(/\.desktop$/, "");
        const plain = sections.filter(s => !s.header);
        let section = id === "" ? null
            : plain.find(s => s.id === id || s.target === id || s.fallback === id)
              || plain.find(s => s.target === "kcm_" + id || s.fallback === "kcm_" + id);
        if (!section && id !== "") {
            const plugin = moduleHost.moduleName(id) ? id : moduleHost.moduleName("kcm_" + id) ? "kcm_" + id : "";
            if (plugin) {
                if (moduleHost.isWidgetModule(plugin)) {
                    moduleHost.openExternal(plugin);
                    return;
                }
                section = { id: plugin, title: moduleHost.moduleName(plugin), kind: "kcm", target: plugin };
            }
        }
        if (section)
            select(section);
        else if (!currentSection)
            select(plain.find(s => s.id === "general"));
        window.show();
        window.raise();
        window.requestActivate();
    }

    Connections {
        target: settingsBus
        function onPageRequested(page) { window.openPage(page); }
    }

    Component.onCompleted: openPage(startPage || "general")

    // ---- The window ---------------------------------------------------------------------
    // Glass behind the floating sidebar; in dark mode behind the whole window,
    // for macOS's wallpaper tinting (below).
    Native.ControlGlass {
        window: window
        maskWindow: false
        surfaces: window.dark
            ? [{ x: 0, y: 0, width: window.width, height: window.height, radius: window.radius }]
            : [{ x: 8, y: 8, width: window.sidebarWidth, height: window.height - 16, radius: 18 }]
    }
    // The body, rounded, with the sidebar's shape cut out so the glass behind
    // it shows through (as macOS's floating sidebar does). macOS 26: white in
    // light mode; in dark mode a dark gray that lets a trace of the wallpaper
    // through ("wallpaper tinting in windows": 40,44,47 over a blue lake).
    function roundedRect(x, y, w, h, r) {
        return `M ${x + r} ${y} H ${x + w - r} A ${r} ${r} 0 0 1 ${x + w} ${y + r} V ${y + h - r}`
             + ` A ${r} ${r} 0 0 1 ${x + w - r} ${y + h} H ${x + r} A ${r} ${r} 0 0 1 ${x} ${y + h - r}`
             + ` V ${y + r} A ${r} ${r} 0 0 1 ${x + r} ${y} Z`;
    }
    Shapes.Shape {
        anchors.fill: parent
        preferredRendererType: Shapes.Shape.CurveRenderer
        Shapes.ShapePath {
            fillColor: window.dark ? Qt.rgba(0.153, 0.153, 0.16, 0.96) : "white"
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
        border.color: window.dark ? Qt.rgba(1, 1, 1, 0.10) : Qt.rgba(0, 0, 0, 0.12)
    }
    Rectangle {
        id: sidebarPanel
        // One point past the glass on every side, covering its bright rim.
        x: 7; y: 7
        width: window.sidebarWidth + 2
        height: window.height - 14
        radius: 19
        // macOS 26's sidebar glass, the same in every MangoOS app: dark, a near-
        // neutral dark gray with a trace of the wallpaper (macOS: 29,34,35 over a
        // lake); light, near-white tinted by the wallpaper (macOS: ~235,249,253).
        // Unfocused, macOS draws the sidebar solid, without the wallpaper
        // (light: 245; selection, traffic lights gray).
        color: window.active ? (window.dark ? Qt.rgba(0.1, 0.105, 0.11, 0.9) : Qt.rgba(0.97, 0.98, 0.99, 0.86))
                             : (window.dark ? Qt.rgba(0.125, 0.13, 0.137, 1) : Qt.rgba(0.96, 0.96, 0.96, 1))
        Behavior on color { ColorAnimation { duration: 180 } }
        border.color: window.dark ? Qt.rgba(1, 1, 1, 0.08) : Qt.rgba(0, 0, 0, 0.06)
        // Drag the window by the sidebar's empty top.
        DragHandler { target: null; onActiveChanged: if (active) window.startSystemMove() }
    }

    // ---- Sidebar: traffic lights, search, sections -----------------------------------------
    Item {
        id: sidebar
        anchors.fill: sidebarPanel

        Row {
            id: lights
            // Centred 26 points from the window's corner, 23 apart, as on macOS.
            x: 12; y: 12
            spacing: 9
            HoverHandler { id: lightsHover }
            // Tell KWin where the green light is, for the larger lights on touch.
            function reportLights() {
                const p = mapToItem(null, 2 * 23 + 7, 7);
                windowButtons.place(p.x, p.y);
            }
            Component.onCompleted: Qt.callLater(reportLights)
            onXChanged: reportLights()
            onYChanged: reportLights()
            Connections { target: window; function onActiveChanged() { lights.reportLights(); } }
            Repeater {
                model: [
                    { color: "#ff5f57", glyph: "×", svg: windowButtons.closeSvg, action: () => window.close() },
                    { color: "#febc2e", glyph: "−", svg: windowButtons.minimizeSvg, action: () => window.showMinimized() },
                    { color: "#28c840", glyph: "+", svg: windowButtons.maximizeSvg, action: () => window.zoom() },
                ]
                delegate: Rectangle {
                    required property var modelData
                    width: 14; height: 14; radius: 7
                    color: modelData.svg ? "transparent" : window.active || lightsHover.hovered ? modelData.color : (window.dark ? Qt.rgba(1, 1, 1, 0.18) : Qt.rgba(0, 0, 0, 0.15))
                    // The window theme's own button, as KWin draws it on other windows.
                    KSvg.SvgItem {
                        anchors.centerIn: parent
                        width: 16; height: 16
                        visible: !!parent.modelData.svg
                        imagePath: parent.modelData.svg
                        elementId: (lightTap.pressed ? "pressed" : lightsHover.hovered ? "hover" : window.active ? "active" : "inactive")
                                   + (!window.active && (lightTap.pressed || lightsHover.hovered) ? "-inactive" : "") + "-center"
                    }
                    Text {
                        anchors.centerIn: parent
                        visible: lightsHover.hovered && !parent.modelData.svg
                        text: parent.modelData.glyph
                        color: Qt.rgba(0, 0, 0, 0.6)
                        font.pixelSize: 11
                        font.bold: true
                    }
                    required property int index
                    TapHandler {
                        id: lightTap
                        onTapped: parent.modelData.action()
                        // Held, the green light opens macOS 26's tiling menu.
                        longPressThreshold: 0.4
                        onLongPressed: if (parent.index === 2) windowButtons.hold(lights.x + parent.x + 7, lights.y + parent.y + 7)
                    }
                }
            }
        }

        // The search pill. (Positions laid over macOS 26: search centred 75
        // points down, the account 120, the first section 173.)
        QQC2.TextField {
            id: search
            x: 10; y: 54
            width: parent.width - 20
            height: 28
            leftPadding: 30
            placeholderText: i18n("Search")
            onTextChanged: window.searchText = text.toLowerCase()
            background: Rectangle {
                radius: 14
                // macOS 26: white with a thin outline in light mode, a lighter wash in dark.
                color: window.dark ? Qt.rgba(1, 1, 1, 0.08) : "white"
                border.width: window.dark ? 0 : 1
                border.color: Qt.rgba(0, 0, 0, 0.08)
                Kirigami.Icon {
                    x: 9; anchors.verticalCenter: parent.verticalCenter
                    width: 14; height: 14
                    source: "search-symbolic"
                    opacity: 0.55
                }
            }
        }

        // The account, under the search as on macOS: picture, name, "Account".
        // Opens Users & Groups.
        Item {
            id: account
            readonly property var me: moduleHost.users().find(p => p.current) || null
            x: 8; y: 91
            width: parent.width - 16
            height: 44
            visible: window.searchText === "" && me !== null
            Rectangle {
                anchors.fill: parent
                radius: 10
                color: Kirigami.Theme.textColor
                opacity: accountTap.pressed ? 0.10 : accountHover.hovered ? 0.05 : 0
            }
            Kirigami.Avatar {
                id: picture
                x: 9
                anchors.verticalCenter: parent.verticalCenter
                width: 36; height: 36
                source: account.me ? account.me.icon : ""
                name: account.me ? (account.me.realName || account.me.userName) : ""
            }
            Column {
                anchors.left: picture.right
                anchors.leftMargin: 9
                anchors.right: parent.right
                anchors.verticalCenter: parent.verticalCenter
                spacing: 1
                QQC2.Label {
                    width: parent.width
                    elide: Text.ElideRight
                    text: account.me ? (account.me.realName || account.me.userName) : ""
                    font.pixelSize: 13
                    font.weight: Font.Bold
                }
                QQC2.Label {
                    text: i18n("Account")
                    opacity: 0.55
                    font.pixelSize: 11
                }
            }
            HoverHandler { id: accountHover }
            TapHandler { id: accountTap; onTapped: window.openPage("users") }
        }

        ListView {
            id: list
            anchors.fill: parent
            anchors.topMargin: window.searchText === "" ? 136 : 84
            anchors.leftMargin: 8
            anchors.rightMargin: 8
            anchors.bottomMargin: 8
            clip: true
            boundsBehavior: Flickable.StopAtBounds
            model: window.sections.filter(s => window.searchText === ""
                ? true : !s.header && s.title.toLowerCase().includes(window.searchText))
            delegate: Item {
                id: row
                required property var modelData
                width: ListView.view.width
                height: modelData.header ? (window.searchText === "" ? 14 : 0) : window.sidebarTile + 12
                visible: height > 0
                readonly property bool selected: window.currentSection && window.currentSection.id === modelData.id
                Rectangle {
                    anchors.fill: parent
                    visible: !row.modelData.header
                    radius: 8
                    color: row.selected ? (window.active ? Kirigami.Theme.highlightColor : (window.dark ? Qt.rgba(1, 1, 1, 0.14) : Qt.rgba(0, 0, 0, 0.16)))
                                        : (hover.hovered ? Qt.rgba(0.5, 0.5, 0.5, 0.12) : "transparent")
                }
                RowLayout {
                    visible: !row.modelData.header
                    anchors.fill: parent
                    anchors.leftMargin: 8
                    spacing: 10
                    Rectangle {
                        id: tile
                        Layout.preferredWidth: window.sidebarTile
                        Layout.preferredHeight: window.sidebarTile
                        radius: window.sidebarTile / 4.2
                        // Tahoe's tiles: lighter at the top, the colour below. The
                        // icon style recolours them: Tinted takes the accent colour,
                        // Dark puts the colour in the glyph, Clear is see-through.
                        readonly property color own: row.modelData.color || "#8e8e93"
                        readonly property bool neutral: Qt.colorEqual(own, "#1c1c1e") || Qt.colorEqual(own, "#8e8e93")
                        readonly property color tint: window.iconStyle === "glass" ? Kirigami.Theme.highlightColor
                            : window.iconStyle === "dark" ? "#232325"
                            : window.iconStyle === "clear" ? (window.dark ? Qt.rgba(1, 1, 1, 0.14) : Qt.rgba(1, 1, 1, 0.6))
                            : own
                        readonly property color glyph: window.iconStyle === "dark" ? (neutral ? "#e5e5ea" : Qt.lighter(own, 1.15))
                            : window.iconStyle === "clear" ? (window.dark ? "#f2f2f7" : "#3a3a3c")
                            : "white"
                        gradient: Gradient {
                            GradientStop { position: 0; color: window.iconStyle === "clear" ? tile.tint : Qt.lighter(tile.tint, window.iconStyle === "dark" ? 1.6 : 1.25) }
                            GradientStop { position: 1; color: tile.tint }
                        }
                        border.width: window.iconStyle === "clear" ? 1 : 0
                        border.color: Qt.rgba(1, 1, 1, window.dark ? 0.22 : 0.7)
                        // MangoOS's own glyphs, drawn centred in a square, so each
                        // sits in the middle of its tile at any size.
                        Kirigami.Icon {
                            anchors.centerIn: parent
                            width: Math.round(window.sidebarTile * 0.66)
                            height: width
                            source: row.modelData.icon || ""
                            isMask: true
                            color: tile.glyph
                        }
                    }
                    QQC2.Label {
                        Layout.fillWidth: true
                        text: row.modelData.title || ""
                        elide: Text.ElideRight
                        font.pixelSize: 13  // as wide as macOS's sidebar text (Inter runs wider than SF Pro)
                        color: row.selected && window.active ? Kirigami.Theme.highlightedTextColor : Kirigami.Theme.textColor
                    }
                }
                HoverHandler { id: hover }
                TapHandler { onTapped: window.select(row.modelData) }
            }
        }
    }

    // ---- Toolbar: back/forward capsule and the page title ----------------------------------------
    Item {
        id: toolbar
        anchors.left: sidebarPanel.right
        anchors.right: parent.right
        anchors.top: parent.top
        height: 52  // macOS 26: the capsule 8 points down, the first group at 52
        DragHandler { target: null; onActiveChanged: if (active) window.startSystemMove() }
        TapHandler { onDoubleTapped: window.zoom() }

        component NavButton: Item {
            id: nav
            property string icon
            property bool active: true
            signal clicked()
            width: 34; height: 30
            Rectangle {
                anchors.centerIn: parent
                width: 30; height: 26; radius: 13
                color: navHover.hovered && nav.active ? Qt.rgba(0.5, 0.5, 0.5, 0.15) : "transparent"
            }
            Kirigami.Icon {
                anchors.centerIn: parent
                width: 16; height: 16
                source: nav.icon
                isMask: true
                color: Kirigami.Theme.textColor
                opacity: nav.active ? 0.9 : 0.3
            }
            HoverHandler { id: navHover }
            TapHandler { enabled: nav.active; onTapped: nav.clicked() }
        }
        Row {
            x: 7
            anchors.verticalCenter: parent.verticalCenter
            spacing: 12
            Rectangle {
                width: navRow.width + 4; height: 36
                radius: 18
                // macOS 26: a white glass capsule floating on a soft shadow.
                color: window.dark ? Qt.rgba(1, 1, 1, 0.08) : "white"
                border.color: window.dark ? Qt.rgba(1, 1, 1, 0.07) : Qt.rgba(0, 0, 0, 0.05)
                Rectangle {
                    z: -1
                    visible: !window.dark
                    anchors.fill: parent; anchors.margins: -1; anchors.topMargin: 0
                    radius: parent.radius + 1
                    color: Qt.rgba(0, 0, 0, 0.05)
                }
                Rectangle {
                    anchors.centerIn: parent
                    width: 1; height: 18
                    color: window.dark ? Qt.rgba(1, 1, 1, 0.12) : Qt.rgba(0, 0, 0, 0.09)
                }
                Row {
                    id: navRow
                    x: 2
                    anchors.verticalCenter: parent.verticalCenter
                    NavButton { icon: "go-previous-symbolic"; active: pages.depth > 1; onClicked: window.goBack() }
                    NavButton { icon: "go-next-symbolic"; active: !!window.forwardSubpage; onClicked: window.goForward() }
                }
            }
            Column {
                anchors.verticalCenter: parent.verticalCenter
                QQC2.Label {
                    // Pages with a header card (General, Focus) show no title here, as on macOS.
                    text: pages.currentItem && !pages.currentItem.hasHeader ? pages.currentItem.title : ""
                    font.pointSize: Kirigami.Theme.defaultFont.pointSize * 1.15
                    font.weight: Font.Bold
                }
                QQC2.Label {
                    visible: text !== ""
                    text: pages.currentItem && pages.currentItem.subtitle !== undefined ? pages.currentItem.subtitle : ""
                    opacity: 0.6
                    font.pointSize: Kirigami.Theme.smallFont.pointSize
                }
            }
        }

        // KDE pages' own buttons (Printers' Add…, Bluetooth's Add Device…),
        // which Plasma shows in its header: on the right of our toolbar.
        Row {
            anchors.right: parent.right
            anchors.rightMargin: 16
            anchors.verticalCenter: parent.verticalCenter
            spacing: 8
            Repeater {
                model: pages.currentItem && pages.currentItem.actions ? pages.currentItem.actions : []
                delegate: QQC2.Button {
                    id: pageAction
                    required property var modelData
                    readonly property var kids: modelData.children ? Array.from(modelData.children).filter(c => c && c.text !== undefined) : []
                    visible: modelData.visible !== false && modelData.text !== ""
                    enabled: modelData.enabled !== false
                    text: modelData.text
                    icon.name: modelData.icon ? modelData.icon.name : ""
                    display: modelData.displayHint !== undefined && (modelData.displayHint & 1) ? QQC2.AbstractButton.IconOnly : QQC2.AbstractButton.TextBesideIcon
                    checkable: !!modelData.checkable
                    checked: !!modelData.checked
                    onClicked: kids.length ? actionMenu.popup(pageAction, 0, height) : modelData.trigger()
                    QQC2.Menu {
                        id: actionMenu
                        Repeater {
                            model: pageAction.kids
                            delegate: QQC2.MenuItem {
                                required property var modelData
                                text: modelData.text
                                icon.name: modelData.icon ? modelData.icon.name : ""
                                enabled: modelData.enabled !== false
                                onTriggered: modelData.trigger()
                            }
                        }
                    }
                }
            }
        }
    }

    // ---- The page ----------------------------------------------------------------------------------
    Kirigami.PageRow {
        id: pages
        anchors.left: sidebarPanel.right
        anchors.leftMargin: 4
        anchors.right: parent.right
        anchors.top: toolbar.bottom
        anchors.bottom: parent.bottom
        anchors.bottomMargin: window.radius / 2
        anchors.rightMargin: 4
        globalToolBar.style: Kirigami.ApplicationHeaderStyle.None
        columnView.columnResizeMode: Kirigami.ColumnView.SingleColumn
        defaultColumnWidth: width
        clip: true
    }

    // ---- Resizing from the edges (the window has no frame) --------------------------------------------
    Repeater {
        model: [
            { edges: Qt.BottomEdge, x: 8, y: -6, w: -16, h: 6, cursor: Qt.SizeVerCursor },
            { edges: Qt.TopEdge, x: 8, y: 0, w: -16, h: 4, cursor: Qt.SizeVerCursor },
        ]
        delegate: MouseArea {
            required property var modelData
            enabled: window.visibility !== Window.Maximized
            x: modelData.x < 0 ? window.width + modelData.x : modelData.x
            y: modelData.y < 0 ? window.height + modelData.y : modelData.y
            width: modelData.w <= 0 ? window.width + modelData.w : modelData.w
            height: modelData.h <= 0 ? window.height + modelData.h : modelData.h
            cursorShape: modelData.cursor
            onPressed: window.startSystemResize(modelData.edges)
        }
    }
}
