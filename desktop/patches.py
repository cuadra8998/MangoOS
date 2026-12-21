#!/usr/bin/env python3
"""MangoOS's patches to the Tahoe installer checkout (src/ folder).

Usage: patches.py <checkout>/src

Each patch replaces one exact snippet. Patches are idempotent: an already
applied patch is skipped, and a snippet that no longer exists (e.g. after a
Tahoe update) stops the install with a clear message instead of guessing.
"""
import pathlib
import sys

TRASH = "offline/plasmoids/org.kde.mac-tahoe-liquid-kde.trashcan/contents/ui/main.qml"

PATCHES = [
    # macOS's pointer is the black arrow in Light and Dark mode alike; Tahoe
    # swaps in a white one for Dark. Keep the black one in both.
    ("scripts/theme_switch.py", "black cursor in dark mode too (switcher)",
     '    cursor = "MacTahoeLiquidKde-Dark" if mode == "dark" else "MacTahoeLiquidKde"\n',
     '    cursor = "MacTahoeLiquidKde"   # MangoOS: macOS keeps the black pointer in Dark mode\n'),
    ("offline/look-and-feel/MacTahoeLiquidKde-Dark/contents/defaults", "black cursor in dark mode too (look)",
     'cursorTheme=MacTahoeLiquidKde-Dark\n', 'cursorTheme=MacTahoeLiquidKde\n'),
    # MangoOS System Settings > Appearance saves the window buttons and shadow
    # level where the theme switcher looks; let it keep them across light/dark.
    ("scripts/theme_switch.py", "keep window buttons and shadows from Settings",
     '        "dock_visibility": ("autohide", "none", "dodgewindows"),\n    }\n',
     '        "dock_visibility": ("autohide", "none", "dodgewindows"),\n'
     '        "window_controls": ("flat", "glassy"),\n'
     '        "shadows": ("none", "soft", "medium", "hard"),\n    }\n'),
    # MangoOS ships no Apple files: Tahoe's fonts (SF Pro), wallpapers and
    # sounds are removed from the image, and MangoOS's free ones are the
    # system's. Keep those installer steps off, even if saved options say on.
    ("scripts/cli.py", "no Apple fonts, wallpapers or sounds (defaults)",
     'DEFAULT_FEATURES["oled_care"] = False\n',
     'DEFAULT_FEATURES["oled_care"] = False\n'
     '# MangoOS: no Apple fonts, wallpapers or sounds (MangoOS ships free ones).\n'
     'MANGOOS_OFF = ("fonts", "wallpapers", "sounds")\n'
     'for _feature in MANGOOS_OFF:\n'
     '    DEFAULT_FEATURES[_feature] = False\n'),
    ("scripts/cli.py", "no Apple fonts, wallpapers or sounds (saved options)",
     '    for k, v in data.items():\n        if k in DEFAULT_FEATURES:\n            out[k] = v\n    return out\n',
     '    for k, v in data.items():\n        if k in DEFAULT_FEATURES:\n            out[k] = v\n'
     '    for k in MANGOOS_OFF:\n        out[k] = False\n    return out\n'),
    # The menu bar logo: by default Tahoe shows the icon theme's
    # start-here-symbolic (an Apple logo). Default to its built-in logo
    # instead, which MangoOS replaces with the mango (menu-icons/apple.svg),
    # and call that choice MangoOS in Tahoe's settings.
    ("offline/plasmoids/org.kde.mac.tahoe.liquid.globalmenu/main.xml", "mango logo by default",
     '    <entry name="menuIconPreset" type="String">\n      <default>custom</default>',
     '    <entry name="menuIconPreset" type="String">\n      <default>apple</default>'),
    ("scripts/system_menu_preferences.py", "mango logo choice named MangoOS",
     '    "apple": "Apple",\n',
     '    "apple": "MangoOS",\n'),
    # The menu bar's logo is a mango (tahoe-overrides/.../menu-icons/apple.svg,
    # original artwork): record that instead of the Apple logo it replaces.
    ("offline/plasmoids/org.kde.mac.tahoe.liquid.globalmenu/qml/menu-icons/sources.json", "mango logo provenance",
     '      "source": "src/offline/icons/MacTahoeLiquidKde-Icons.tar.zst:MacTahoeLiquidKde-Icons/status/symbolic/start-here-symbolic.svg",\n      "sha256": "4f8291bde3e9285f5cba94532396e3b13cc64e9f5420086a8995031729cddf62"\n',
     '      "source": "MangoOS original artwork (mango logo)",\n      "license": "GPL-3.0-or-later",\n      "sha256": "4f0c8e873ca67af4ffbca741350197ba38ee7b8fc241a3c2cfcc4b86c1045df2"\n'),
    # The menu bar's Wi-Fi icon showed full bars at any signal: Tahoe maps
    # every network-wireless-* name to one glyph. Keep Plasma's signal
    # (the number in the name) as macOS's three levels.
    ("offline/plasmoids/org.kde.mac-tahoe-liquid-kde.controlcenter/contents/ui/ControlStyle.js", "Wi-Fi signal bars",
     '    if (/^network-wireless/.test(name)) name = /off|disabled|unavailable/.test(name) ? "network-wireless-offline" : "network-wireless";\n',
     '    if (/^network-wireless/.test(name)) {\n'
     '        // MangoOS: the signal as macOS\'s three levels (dimmed arcs below full).\n'
     '        const signal = /(\\d+)/.exec(name);\n'
     '        if (!/off|disabled|unavailable/.test(name) && signal && Number(signal[1]) < 67)\n'
     '            return Qt.resolvedUrl("symbols/mttkde-control-wifi-" + (Number(signal[1]) < 34 ? 1 : 2) + ".svg");\n'
     '        name = /off|disabled|unavailable/.test(name) ? "network-wireless-offline" : "network-wireless";\n'
     '    }\n'),
    # One Settings app: the theme's "Acrylic Glass" paintbrush in the menu
    # bar opens its own glass editor, which MangoOS System Settings already
    # reaches (Appearance > More > Window Style). Don't add it to the menu
    # bar, and don't put it back when the status icons are reordered.
    ("offline/layouts/mac-tahoe.js", "no Acrylic Glass menu bar widget",
     '    bar.addWidget("org.kde.mac-tahoe-liquid-kde.acrylicglass");\n',
     '    // MangoOS: Acrylic Glass lives in System Settings, not the menu bar.\n'),
    ("offline/look-and-feel/MacTahoeLiquidKde-Dark/contents/layouts/org.kde.plasma.desktop-layout.js", "no Acrylic Glass menu bar widget (dark)",
     'bar.addWidget("org.kde.mac-tahoe-liquid-kde.acrylicglass");\n',
     '// MangoOS: Acrylic Glass lives in System Settings, not the menu bar.\n'),
    ("offline/look-and-feel/MacTahoeLiquidKde-Light/contents/layouts/org.kde.plasma.desktop-layout.js", "no Acrylic Glass menu bar widget (light)",
     'bar.addWidget("org.kde.mac-tahoe-liquid-kde.acrylicglass");\n',
     '// MangoOS: Acrylic Glass lives in System Settings, not the menu bar.\n'),
    ("offline/layouts/migrate-status-controls.js", "don't re-add Acrylic Glass",
     "if (themed && wifi && !widgets.some(function (w) { return w.type === glassId; })) {",
     "if (false) { // MangoOS: no Acrylic Glass widget in the menu bar"),
    # Atomic Fedora (Bazzite): /home is a symlink to /var/home and the passwd
    # entry says /home/<user>. Tahoe's owned-assets code refuses any path that
    # goes through a symlink, so resolve the user's home to its real path.
    ("scripts/cli.py", "/home -> /var/home",
     "user_home = pwd.getpwuid(sudo_uid).pw_dir",
     "user_home = os.path.realpath(pwd.getpwuid(sudo_uid).pw_dir)  # MangoOS: /home is a symlink on atomic Fedora"),

    # The boot splash is built into the MangoOS image (initramfs); the
    # installer's own dracut rebuild into /boot fails on Bazzite.
    ("scripts/installer_choices.py", "no boot splash on Bazzite",
     "nautilus_bookmarks=True, plymouth=True,",
     "nautilus_bookmarks=True, plymouth=False,"),  # no inline comment: the line continues

    # macOS keeps the black pointer in dark mode; Tahoe switches to a white one.
    ("scripts/theme_switch.py", "black cursor in dark mode",
     'laf, icon, cursor = LAF_DARK, "MacTahoeLiquidKde-Icons-dark", "MacTahoeLiquidKde-Dark"',
     'laf, icon, cursor = LAF_DARK, "MacTahoeLiquidKde-Icons-dark", "MacTahoeLiquidKde"'),

    # Recent apps in the Dock are optional, like macOS's "Show suggested and
    # recent apps in Dock" (Settings > Dock > Behavior), off by default.
    ("offline/plasmoids/org.kde.mac.tahoe.liquid.taskmanager/contents/config/main.xml",
     "recent apps setting (schema)",
     '    <entry name="dockMagnification" type="Int">\n',
     '    <entry name="showRecentApps" type="Bool">\n'
     '      <label>MangoOS: show suggested and recent apps after the Dock divider.</label>\n'
     '      <default>false</default>\n'
     '    </entry>\n'
     '    <entry name="dockMagnification" type="Int">\n'),
    ("scripts/dock_preferences.py", "recent apps setting (Settings switch)",
     '    "reverseMode": "Reverse where new tasks appear",\n',
     '    "reverseMode": "Reverse where new tasks appear",\n'
     '    "showRecentApps": "Show suggested and recent apps in Dock",\n'),
    ("offline/plasmoids/org.kde.mac-tahoe-liquid-kde.dockseparator/contents/ui/main.qml",
     "recent apps setting (Dock divider)",
     "    readonly property var excluded: manager?.visibleAppIds || []\n",
     "    readonly property var excluded: manager?.visibleAppIds || []\n"
     "    // MangoOS: recent apps are optional (Settings > Dock > Behavior).\n"
     "    readonly property var managerConfig: manager ? manager.Plasmoid.configuration : null\n"
     "    readonly property bool showRecentApps: managerConfig ? managerConfig.showRecentApps === true : false\n"
     "    onShowRecentAppsChanged: Qt.callLater(updateRecentApps)\n"),
    ("offline/plasmoids/org.kde.mac-tahoe-liquid-kde.dockseparator/contents/ui/main.qml",
     "recent apps setting (limit)",
     "for (let row = 0; row < history.count && result.length < 3; ++row) {",
     "for (let row = 0; row < history.count && result.length < (root.showRecentApps ? 3 : 0); ++row) {"),

    # Trash: count trash records (info/*.trashinfo) like file managers do.
    # Counting raw files/ entries kept the icon "full" forever when an
    # orphaned item without a .trashinfo record was left behind.
    (TRASH, "Trash state follows real trash records",
     '"ls -1A \\"$HOME/.local/share/Trash/files/\\" 2>/dev/null | wc -l"',
     '"ls -1A \\"$HOME/.local/share/Trash/info/\\" 2>/dev/null | grep -c \'\\\\.trashinfo$\'"  // MangoOS: count trash records like file managers do'),

    # Trash: macOS plays a sound when the Trash is emptied.
    (TRASH, "empty-trash sound (command)",
     "    property bool containsAcceptableDrag: false\n",
     "    property bool containsAcceptableDrag: false\n"
     "    // MangoOS: macOS plays a sound when the Trash is emptied.\n"
     "    readonly property string emptySoundCmd: \"sh -c 't=$(kreadconfig6 --file kdeglobals --group Sounds --key Theme); "
     "f=\\\"$HOME/.local/share/sounds/$t/stereo/trash-empty.oga\\\"; "
     "if [ -f \\\"$f\\\" ]; then pw-play \\\"$f\\\"; else canberra-gtk-play -i trash-empty; fi'\"\n"),
    # Menu bar: like macOS, show app status icons (Steam, Discord, ...)
    # directly and never draw the system tray's overflow arrow.
    ("offline/layouts/mac-tahoe.js", "no tray overflow arrow",
     '    tray.writeConfig("iconSpacing", 3);\n',
     '    tray.writeConfig("iconSpacing", 3);\n'
     '    // MangoOS: macOS shows app status icons directly; no overflow arrow.\n'
     '    tray.writeConfig("hiddenItems", "");\n'
     '    tray.writeConfig("showAllItems", true);\n'),

    # About This Mac: bundle the laptop picture used by MangoOS's AboutWindow.qml.
    ("offline/plasmoids/org.kde.mac.tahoe.liquid.globalmenu/CMakeLists.txt",
     "About This Mac laptop picture",
     "        qml/about-computer.svg\n",
     "        qml/about-computer.svg\n        qml/about-laptop.svg\n"),

    (TRASH, "empty-trash sound (trigger)",
     "                if (n !== root.trashCount) {\n                    root.trashCount = n;\n",
     "                if (n !== root.trashCount) {\n"
     "                    if (root.trashCount > 0 && n === 0) {\n"
     "                        executable.exec(root.emptySoundCmd);  // MangoOS\n"
     "                    }\n"
     "                    root.trashCount = n;\n"),
    # macOS Dock magnification goes far past Tahoe's 150% limit (the
    # magnified icons are drawn in an overlay above the Dock).
    ("offline/plasmoids/org.kde.mac.tahoe.liquid.taskmanager/contents/config/main.xml",
     "magnification up to 250% (schema)",
     "      <default>110</default>\n      <min>100</min>\n      <max>150</max>",
     "      <default>110</default>\n      <min>100</min>\n      <max>250</max>"),
    ("offline/plasmoids/org.kde.mac.tahoe.liquid.taskmanager/contents/ui/ConfigAppearance.qml",
     "magnification up to 250% (widget settings)",
     "            from: 100\n            to: 150\n            stepSize: 5",
     "            from: 100\n            to: 250\n            stepSize: 5"),
    ("scripts/dock_preferences.py", "magnification up to 250% (Tahoe settings)",
     'RANGES = {"dockMagnification": (100, 150),',
     'RANGES = {"dockMagnification": (100, 250),'),
    # macOS shows an app's own app menu under its bold name. Qt apps such as
    # MangoOS's Finder export it as a first menu titled with the app's name;
    # fold that into the name's menu instead of listing the name twice.
    ("offline/plasmoids/org.kde.mac.tahoe.liquid.globalmenu/appmenumodel.h", "app menu under the app name (declarations)",
     "    void refreshWindowActions(QMenu *menu);\n",
     "    void refreshWindowActions(QMenu *menu);\n"
     "    // MangoOS: the app's own first menu when it is titled with the app's name.\n"
     "    QMenu *applicationMenu() const;\n"
     "    int appMenuOffset() const;\n"),
    ("offline/plasmoids/org.kde.mac.tahoe.liquid.globalmenu/appmenumodel.cpp", "app menu under the app name (helpers)",
     "bool AppMenuModel::enableGenericMenu() const { return m_enableGenericMenu; }",
     "int AppMenuModel::appMenuOffset() const\n"
     "{\n"
     "    if (!m_menuAvailable || !m_menu || !m_tasksModel->activeTask().isValid()) return 0;\n"
     "    const auto actions = m_menu->actions();\n"
     "    if (actions.isEmpty() || !actions.first()->menu()) return 0;\n"
     "    QString title = actions.first()->text();\n"
     "    title.remove(QLatin1Char('&'));\n"
     "    return title.compare(activeAppName(), Qt::CaseInsensitive) == 0 ? 1 : 0;\n"
     "}\n\n"
     "QMenu *AppMenuModel::applicationMenu() const\n"
     "{\n"
     "    return appMenuOffset() ? m_menu->actions().first()->menu() : nullptr;\n"
     "}\n\n"
     "bool AppMenuModel::enableGenericMenu() const { return m_enableGenericMenu; }"),
    # The app's own name menu leaves the menu list: Tahoe 0.108 builds rows,
    # data, updates and activation from presentationActions().
    ("offline/plasmoids/org.kde.mac.tahoe.liquid.globalmenu/appmenumodel.cpp", "app menu under the app name (menus)",
     "    auto actions = m_menu->actions();\n    actions.removeOne(applicationHelp());\n",
     "    auto actions = m_menu->actions();\n    if (appMenuOffset()) actions.removeFirst();  // MangoOS: under the app name\n    actions.removeOne(applicationHelp());\n"),
    ("offline/plasmoids/org.kde.mac.tahoe.liquid.globalmenu/appmenuapplet.cpp", "app menu under the app name (name menu)",
     "    auto* closeAction = m_windowMenu->addAction(i18n(\"Close %1\",",
     "    if (auto *application = appModel->applicationMenu()) {\n"
     "        bool added = false;\n"
     "        for (QAction *action : application->actions()) {\n"
     "            QString text = action->text();\n"
     "            text.remove(QLatin1Char('&'));\n"
     "            if (text.startsWith(i18n(\"About\"))) continue; // ours above\n"
     "            if (!added) { m_windowMenu->addSeparator(); added = true; }\n"
     "            m_windowMenu->addAction(action);\n"
     "        }\n"
     "        if (added) m_windowMenu->addSeparator();\n"
     "    }\n"
     "    auto* closeAction = m_windowMenu->addAction(i18n(\"Close %1\","),
    # About This Computer draws its own traffic lights on the side this helper
    # reports, but it only read ~/.config. MangoOS sets the buttons on the left
    # as a system default (/etc/xdg/kwinrc), so a user with no button setting
    # of their own got KDE's built-in right side. Read the system defaults
    # first, then the user's files, as KWin does.
    ("scripts/about_info.py", "About window: buttons on the side KWin uses",
     '    for path in (config / "kdedefaults/kwinrc", config / "kwinrc"):\n',
     '    system = [Path(p) / "kwinrc" for p in reversed(\n'
     '        (os.environ.get("XDG_CONFIG_DIRS") or "/etc/xdg").split(":")) if p]  # MangoOS\n'
     '    for path in (*system, config / "kdedefaults/kwinrc", config / "kwinrc"):\n'),
    # Notification Center's clear button, as on macOS: an ⊗ that widens into
    # "Clear All" while the pointer is on it. (Control Center's list keeps
    # the plain ⊗.) Its glass grows with it.
    ("offline/plasmoids/org.kde.mac-tahoe-liquid-kde.controlcenter/contents/ui/NotificationsView.qml", "Clear All button (size)",
     '            implicitWidth: 20; implicitHeight: 20\n            Accessible.name: i18n("Clear History")\n',
     '            readonly property bool expanded: view.standalone && (hovered || visualFocus)  // MangoOS\n'
     '            implicitWidth: expanded ? clearText.implicitWidth + 20 : 20; implicitHeight: 20\n'
     '            Behavior on implicitWidth { NumberAnimation { duration: 150; easing.type: Easing.OutCubic } }\n'
     '            Accessible.name: view.standalone ? i18n("Clear All") : i18n("Clear History")\n'),
    ("offline/plasmoids/org.kde.mac-tahoe-liquid-kde.controlcenter/contents/ui/NotificationsView.qml", "Clear All button (label)",
     '            contentItem: Kirigami.Icon {\n                id: clearMark\n',
     '            contentItem: Item {\n'
     '              Text {\n'
     '                id: clearText\n'
     '                anchors.centerIn: parent\n'
     '                visible: clear.expanded\n'
     '                text: i18n("Clear All")\n'
     '                color: clearMark.color\n'
     '                font.family: "SF Pro Text"; font.pixelSize: 11; font.weight: Font.DemiBold\n'
     '              }\n'
     '              Kirigami.Icon {\n'
     '                id: clearMark\n'
     '                anchors.fill: parent\n'
     '                visible: !clear.expanded\n'),
    ("offline/plasmoids/org.kde.mac-tahoe-liquid-kde.controlcenter/contents/ui/NotificationsView.qml", "Clear All button (close)",
     '                        ? popup.foregroundFor(clearMark, base) : base;\n                }\n            }\n'
     '            onClicked: view.history.clear(Notifications.Notifications.ClearExpired)\n',
     '                        ? popup.foregroundFor(clearMark, base) : base;\n                }\n            }\n'
     '            }  // MangoOS: end of the Clear All label\n'
     '            onClicked: view.history.clear(Notifications.Notifications.ClearExpired)\n'),
    # The menu bar's date and time opens Notification Center, as on macOS
    # (the calendar is one of its widgets), instead of Tahoe's calendar popup.
    # Without the notifications widget on the panel, the calendar popup stays.
    ("offline/plasmoids/org.kde.mac-tahoe-liquid-kde.controlcenter/contents/ui/StatusTrayStyle.qml", "clock opens Notification Center (find it)",
     '                clock: style.clock\n',
     '                clock: style.clock\n'
     '                notificationCenter: style.applet("org.kde.mac-tahoe-liquid-kde.notifications")  // MangoOS\n'),
    ("offline/plasmoids/org.kde.mac-tahoe-liquid-kde.controlcenter/contents/ui/PanelCalendar.qml", "clock opens Notification Center (open it)",
     '    required property Item clock\n',
     '    required property Item clock\n'
     '    property Item notificationCenter: null  // MangoOS\n'
     '    function toggle() {\n'
     '        if (notificationCenter?.plasmoid) notificationCenter.plasmoid.activated();\n'
     '        else popup.visible = !popup.visible;\n'
     '    }\n'),
    ("offline/plasmoids/org.kde.mac-tahoe-liquid-kde.controlcenter/contents/ui/PanelCalendar.qml", "clock opens Notification Center (click)",
     '        Accessible.onPressAction: popup.visible = !popup.visible\n'
     '        Keys.onSpacePressed: popup.visible = !popup.visible\n'
     '        Keys.onReturnPressed: popup.visible = !popup.visible\n'
     '        acceptedButtons: Qt.LeftButton\n'
     '        onClicked: popup.visible = !popup.visible\n',
     '        Accessible.onPressAction: calendar.toggle()\n'
     '        Keys.onSpacePressed: calendar.toggle()\n'
     '        Keys.onReturnPressed: calendar.toggle()\n'
     '        acceptedButtons: Qt.LeftButton\n'
     '        onClicked: calendar.toggle()\n'),
    # The menu bar's app name in bold, as macOS sets it (Tahoe: semibold).
    ("offline/plasmoids/org.kde.mac.tahoe.liquid.globalmenu/qml/main.qml", "menu bar app name in bold",
     '            text: appMenuModel.activeAppName\n            font.weight: Font.DemiBold\n',
     '            text: appMenuModel.activeAppName\n            font.weight: Font.Bold  // MangoOS\n'),
    # The bold app name at macOS's width: Tahoe tightens all menu bar text
    # (-0.35), which suits the menus but made the name 8 points narrower than
    # macOS's, pushing every menu after it left. Measured against macOS 26.
    ("offline/plasmoids/org.kde.mac.tahoe.liquid.globalmenu/qml/MenuDelegate.qml", "menu bar app name at macOS's width",
     "        font.letterSpacing: controlRoot.horizontalBar ? -0.35 : 0\n",
     "        font.letterSpacing: controlRoot.horizontalBar ? (controlRoot.font.weight >= Font.Bold ? 0.2 : -0.35) : 0  // MangoOS\n"),
    # Window corners as MangoOS measured them against macOS 26: 26 points
    # (Tahoe 0.108 fixes 22 in the effect), and KWin rounds windows that draw
    # their own frame too (Finder, System Settings), so they get one smooth
    # edge instead of their own small corner inside KWin's outline.
    ("scripts/rounded_corners_compat.py", "window corners at 26 points",
     "CORNER_RADIUS = 22\n",
     "CORNER_RADIUS = 26  # MangoOS: measured against macOS 26\n"),
    ("scripts/rounded_corners_compat.py", "KWin rounds client-drawn frames",
     "    return (nativeFinderEdge || clientFrame) && !isMaximized",
     "    Q_UNUSED(clientFrame) // MangoOS: KWin rounds these too, one 26-point edge\n    return nativeFinderEdge && !isMaximized"),
    # Launchpad and Spotlight only: no button in the menu bar (the Dock and
    # the Spotlight icon open them), as MangoOS's launcher did before.
    ("offline/plasmoids/org.kde.mac-tahoe-liquid-kde.launcher/contents/ui/main.qml", "no Launchpad button in the menu bar (state)",
     "    Plasmoid.status: usesAppsPin ? PlasmaCore.Types.HiddenStatus\n",
     "    // MangoOS: in the menu bar it only provides Launchpad and Spotlight.\n    readonly property bool hideButton: usesAppsPin || Plasmoid.location === PlasmaCore.Types.TopEdge\n    Plasmoid.status: hideButton ? PlasmaCore.Types.HiddenStatus\n"),
    ("offline/plasmoids/org.kde.mac-tahoe-liquid-kde.launcher/contents/ui/main.qml", "no Launchpad button in the menu bar (minimum width)",
     "    Layout.minimumWidth: usesAppsPin ? 0 :",
     "    Layout.minimumWidth: hideButton ? 0 :"),
    ("offline/plasmoids/org.kde.mac-tahoe-liquid-kde.launcher/contents/ui/main.qml", "no Launchpad button in the menu bar (preferred width)",
     "    Layout.preferredWidth: usesAppsPin ? 0 :",
     "    Layout.preferredWidth: hideButton ? 0 :"),
    ("offline/plasmoids/org.kde.mac-tahoe-liquid-kde.launcher/contents/ui/main.qml", "no Launchpad button in the menu bar (maximum width)",
     "    Layout.maximumWidth: usesAppsPin ? 0 :",
     "    Layout.maximumWidth: hideButton ? 0 :"),
    ("offline/plasmoids/org.kde.mac-tahoe-liquid-kde.launcher/contents/ui/main.qml", "no Launchpad button in the menu bar (minimum height)",
     "    Layout.minimumHeight: usesAppsPin ? 0 :",
     "    Layout.minimumHeight: hideButton ? 0 :"),
    ("offline/plasmoids/org.kde.mac-tahoe-liquid-kde.launcher/contents/ui/main.qml", "no Launchpad button in the menu bar (preferred height)",
     "    Layout.preferredHeight: usesAppsPin ? 0 :",
     "    Layout.preferredHeight: hideButton ? 0 :"),
    ("offline/plasmoids/org.kde.mac-tahoe-liquid-kde.launcher/contents/ui/main.qml", "no Launchpad button in the menu bar (maximum height)",
     "    Layout.maximumHeight: usesAppsPin ? 0 :",
     "    Layout.maximumHeight: hideButton ? 0 :"),
    ("offline/plasmoids/org.kde.mac-tahoe-liquid-kde.launcher/contents/ui/main.qml", "no Launchpad button in the menu bar (button)",
     "        CompactRepresentation { }\n",
     "        CompactRepresentation { visible: !kicker.hideButton }\n"),
    # macOS's tinted menu bar: the wallpaper under it, very widely blurred,
    # 0.87 as bright and 1.15 as saturated (measured on macOS 26), as a
    # band with a flat lower edge; light text on it until the bar is light.
    # The panel ink samples it (16 colours across); the menu paints them.
    ('offline/plasmoids/org.kde.mac.tahoe.liquid.taskmanager/launcher/panelwallpaper.cpp', 'menu bar tint: includes',
     '#include <limits>\n',
     '#include <limits>\n#include <algorithm>\n#include <array>\n#include <cmath>\n'),
    ('offline/plasmoids/org.kde.mac.tahoe.liquid.taskmanager/launcher/panelwallpaper.cpp', 'menu bar tint: property',
     '    Q_PROPERTY(quint64 revision READ revision NOTIFY changed)\npublic:\n    PanelInk(',
     '    Q_PROPERTY(quint64 revision READ revision NOTIFY changed)\n    Q_PROPERTY(QVariantList barColors READ barColors NOTIFY changed)\npublic:\n    PanelInk('),
    ('offline/plasmoids/org.kde.mac.tahoe.liquid.taskmanager/launcher/panelwallpaper.cpp', 'menu bar tint: getter',
     '    QColor baseForeground() const { return m_foreground; }\n',
     '    QColor baseForeground() const { return m_foreground; }\n    QVariantList barColors() const { return m_barColors; }\n'),
    ('offline/plasmoids/org.kde.mac.tahoe.liquid.taskmanager/launcher/panelwallpaper.cpp', 'menu bar tint: member',
     '    QColor m_foreground = Qt::black;\n',
     '    QColor m_foreground = Qt::black;\n    QVariantList m_barColors;\n'),
    ('offline/plasmoids/org.kde.mac.tahoe.liquid.taskmanager/launcher/panelwallpaper.cpp', 'menu bar tint: sampling',
     '        double light = 0;\n        int count = 0;\n        const QRectF band(panel.x(), panel.y() + panel.height() / 2., panel.width(), 1);\n        GlassInk::zonePoints(band, 15, [&](QPointF point) {\n            const auto color = pixel(point);\n            if (color.isValid()) {\n                light += GlassInk::luminance(color);\n                ++count;\n            }\n        });\n        if (!count) return;\n        const QColor requested = GlassInk::isLightInk(light / count) ? Qt::black : Qt::white;\n',
     "        // MangoOS: macOS's menu bar. Its tint is the wallpaper under and just\n        // below it, blurred very widely, a shade darker and richer: 16 colours\n        // across, each a linear-light average three segments wide. Measured\n        // on macOS 26: 0.87 as bright and 1.15 as saturated as the wallpaper.\n        constexpr int segments = 16, perSegment = 4, columns = segments * perSegment, rows = 6;\n        const auto linear = [](double x) { return x <= .04045 ? x / 12.92 : std::pow((x + .055) / 1.055, 2.4); };\n        const auto encode = [](double x) {\n            x = std::clamp(x, 0., 1.);\n            return x <= .0031308 ? 12.92 * x : 1.055 * std::pow(x, 1 / 2.4) - .055;\n        };\n        std::array<std::array<double, 3>, columns> cells{};\n        std::array<int, columns> counts{};\n        for (int c = 0; c < columns; ++c) {\n            for (int r = 0; r < rows; ++r) {\n                const QPointF point(panel.x() + (c + .5) * panel.width() / columns,\n                                    panel.y() + (r + .5) * panel.height() * 3. / rows);\n                const auto color = pixel(point);\n                if (!color.isValid()) continue;\n                cells[c][0] += linear(color.redF());\n                cells[c][1] += linear(color.greenF());\n                cells[c][2] += linear(color.blueF());\n                ++counts[c];\n            }\n        }\n        QVariantList bar;\n        double light = 0;\n        for (int s = 0; s < segments; ++s) {\n            std::array<double, 3> sum{};\n            int n = 0;\n            const int centre = s * perSegment + perSegment / 2;\n            for (int c = std::max(0, centre - 6); c < std::min(columns, centre + 6); ++c) {\n                for (int k = 0; k < 3; ++k) sum[k] += cells[c][k];\n                n += counts[c];\n            }\n            if (!n) return;\n            QColor color = QColor::fromRgbF(encode(sum[0] / n), encode(sum[1] / n), encode(sum[2] / n));\n            float hue, saturation, value, alpha;\n            color.getHsvF(&hue, &saturation, &value, &alpha);\n            color = QColor::fromHsvF(std::max(hue, 0.f), std::min(1.f, saturation * 1.15f), value * .87f);\n            bar.append(color);\n            light += GlassInk::luminance(color);\n        }\n        if (bar != m_barColors) {\n            m_barColors = bar;\n            samplesChanged();\n        }\n        // macOS keeps light text on its tinted bar until the bar itself is\n        // light, well past the equal-contrast point (white at 0.23 on macOS 26).\n        const QColor requested = light / segments > .3 ? Qt::black : Qt::white;\n"),
    ('offline/plasmoids/org.kde.mac.tahoe.liquid.globalmenu/qml/main.qml', 'menu bar tint: no scrim on the tinted bar',
     '        readonly property real shadowStrength: menuInk.foreground.hslLightness > 0.5 ? 0.128 : 0\n',
     '        readonly property real shadowStrength: menuInk.foreground.hslLightness > 0.5 && !macBar.visible ? 0.128 : 0\n'),
    ('offline/plasmoids/org.kde.mac.tahoe.liquid.globalmenu/qml/main.qml', 'menu bar tint: the bar',
     '        Repeater {\n            model: barTint.cornerExtent > 0 ? 2 : 0\n',
     "        // MangoOS: macOS's tinted menu bar, under the scrim and the applets:\n        // the wallpaper under it, widely blurred (16 colours from the panel\n        // ink, blended across the width).\n        Item {\n            id: macBar\n            anchors.fill: parent\n            z: -1\n            readonly property var colors: {\n                const source = menuInk.panelSource;\n                if (!source) return [];\n                source.revision;\n                return source.barColors ?? [];\n            }\n            visible: colors.length > 1\n            Repeater {\n                model: macBar.colors.length + 1\n                delegate: Rectangle {\n                    required property int index\n                    readonly property int count: macBar.colors.length\n                    readonly property real step: macBar.width / count\n                    x: index === 0 ? 0 : (index - 0.5) * step\n                    width: index === 0 || index === count ? step / 2 : step\n                    height: macBar.height\n                    gradient: Gradient {\n                        orientation: Gradient.Horizontal\n                        GradientStop { position: 0; color: macBar.colors[Math.max(0, index - 1)] }\n                        GradientStop { position: 1; color: macBar.colors[Math.min(count - 1, index)] }\n                    }\n                }\n            }\n        }\n\n        Repeater {\n            model: barTint.cornerExtent > 0 ? 2 : 0\n"),

    # About This Mac: macOS 26's glass, the wallpaper blurred to an even wash,
    # richer in colour (its red drained off the sky), behind the window's
    # near-black tint (AboutWindow.qml). The same in every glass preset.
    ("offline/kwin-effects/acrylic-glass/src/presets.json", "About This Mac glass",
     "      \"about\": {\n        \"BlurStrength\": 2.61,\n        \"Brightness\": 0.95,\n        \"DarkGradientOverlay\": true,\n        \"GradientBottomColor\": \"#ffffff\",\n        \"GradientCenterColor\": \"#ffffff\",\n        \"GradientCenterPosition\": 0.3,\n        \"GradientTopColor\": \"#ffffff\",\n        \"GradientTopOpacity\": 0.46,\n        \"HighlightWidth\": 20,\n        \"MagnifyGlassStrength\": 0.2,\n        \"RefractionWidth\": 38.32,\n        \"RgbDriftStrength\": 6.79,\n        \"SurfaceTransparencyDark\": 99,\n        \"SurfaceTransparencyLight\": 91\n      }",
     "      \"about\": {\n        \"BlurStrength\": 15,\n        \"Brightness\": 0.95,\n        \"DarkGradientOverlay\": true,\n        \"GradientBottomColor\": \"#ffffff\",\n        \"GradientCenterColor\": \"#ffffff\",\n        \"GradientCenterPosition\": 0.3,\n        \"GradientTopColor\": \"#ffffff\",\n        \"GradientTopOpacity\": 0.46,\n        \"HighlightWidth\": 20,\n        \"MagnifyGlassStrength\": 0.2,\n        \"RefractionWidth\": 38.32,\n        \"Saturation\": 1.7,\n        \"RgbDriftStrength\": 6.79,\n        \"SurfaceTransparencyDark\": 97,\n        \"SurfaceTransparencyLight\": 91\n      }"),
    ("offline/kwin-effects/acrylic-glass/src/presets.json", "About This Mac glass",
     "      \"about\": {\n        \"BlurStrength\": 7.01,\n        \"Brightness\": 0.95,\n        \"GradientBottomColor\": \"#ffffff\",\n        \"GradientCenterColor\": \"#ffffff\",\n        \"GradientCenterOpacity\": 0,\n        \"GradientCenterPosition\": 0.3,\n        \"GradientTopColor\": \"#ffffff\",\n        \"GradientTopOpacity\": 0,\n        \"HighlightWidth\": 20,\n        \"MagnifyGlassStrength\": 0.2,\n        \"RefractionWidth\": 40,\n        \"RgbDriftStrength\": 1,\n        \"SurfaceTransparencyDark\": 99,\n        \"SurfaceTransparencyLight\": 10.63\n      }",
     "      \"about\": {\n        \"BlurStrength\": 15,\n        \"Brightness\": 0.95,\n        \"GradientBottomColor\": \"#ffffff\",\n        \"GradientCenterColor\": \"#ffffff\",\n        \"GradientCenterOpacity\": 0,\n        \"GradientCenterPosition\": 0.3,\n        \"GradientTopColor\": \"#ffffff\",\n        \"GradientTopOpacity\": 0,\n        \"HighlightWidth\": 20,\n        \"MagnifyGlassStrength\": 0.2,\n        \"RefractionWidth\": 40,\n        \"Saturation\": 1.7,\n        \"RgbDriftStrength\": 1,\n        \"SurfaceTransparencyDark\": 97,\n        \"SurfaceTransparencyLight\": 10.63\n      }"),
    ("offline/kwin-effects/acrylic-glass/src/presets.json", "About This Mac glass",
     "      \"about\": {\n        \"BlurStrength\": 15.65,\n        \"Brightness\": 0.95,\n        \"GradientBottomColor\": \"#ffffff\",\n        \"GradientCenterColor\": \"#ffffff\",\n        \"GradientCenterPosition\": 0.3,\n        \"GradientTopColor\": \"#ffffff\",\n        \"HighlightWidth\": 20,\n        \"MagnifyGlassStrength\": 0.024,\n        \"RefractionWidth\": 45,\n        \"RgbDriftStrength\": 7.5,\n        \"SurfaceTransparencyDark\": 81.56,\n        \"SurfaceTransparencyLight\": 0\n      }",
     "      \"about\": {\n        \"BlurStrength\": 15,\n        \"Brightness\": 0.95,\n        \"GradientBottomColor\": \"#ffffff\",\n        \"GradientCenterColor\": \"#ffffff\",\n        \"GradientCenterPosition\": 0.3,\n        \"GradientTopColor\": \"#ffffff\",\n        \"HighlightWidth\": 20,\n        \"MagnifyGlassStrength\": 0.024,\n        \"RefractionWidth\": 45,\n        \"Saturation\": 1.7,\n        \"RgbDriftStrength\": 7.5,\n        \"SurfaceTransparencyDark\": 97,\n        \"SurfaceTransparencyLight\": 0\n      }"),
    # Light mode: macOS 26's Launchpad and Spotlight are bright frosted glass
    # with dark text. Tahoe draws them as dark glass in both modes (KWin
    # rolls bright backdrops down under white text). Keep that for Dark mode
    # only, and give Light mode white glass, dark ink and light pills.
    ('offline/kwin-effects/acrylic-glass/src/effect.cpp', 'light Launchpad and Spotlight glass (KWin)',
     '    const float surfaceOpacity = material.launcherTint ? opacity : opacity * opacity;\n',
     '    // MangoOS: Launchpad and Spotlight roll bright backdrops down for white\n    // text in Dark mode only; Light mode is bright glass with dark text.\n    const bool launcherTint = material.launcherTint && windowPalette.color(QPalette::Window).lightnessF() < 0.5;\n    const float surfaceOpacity = launcherTint ? opacity : opacity * opacity;\n'),
    ('offline/kwin-effects/acrylic-glass/src/effect.cpp', 'light Launchpad and Spotlight glass (KWin)',
     '        m_roundedOnscreenPass.shader->setUniform(m_roundedOnscreenPass.launcherTintLocation, int(material.launcherTint));\n',
     '        m_roundedOnscreenPass.shader->setUniform(m_roundedOnscreenPass.launcherTintLocation, int(launcherTint));\n'),
    ('offline/plasmoids/org.kde.mac-tahoe-liquid-kde.launcher/contents/ui/CategoryPill.qml', 'light Launchpad and Spotlight',
     'import QtQuick\nimport QtQuick.Controls as Controls\n',
     'import QtQuick\nimport org.kde.kirigami as Kirigami\nimport QtQuick.Controls as Controls\n'),
    ('offline/plasmoids/org.kde.mac-tahoe-liquid-kde.launcher/contents/ui/CategoryPill.qml', 'light Launchpad and Spotlight',
     '    property color textInk: "#f7f7f8"\n',
     '    // MangoOS: Light mode\'s pills are white glass with dark grey labels.\n    readonly property bool light: Kirigami.Theme.backgroundColor.hslLightness >= 0.5\n    property color textInk: light ? "#3c3c43" : "#f7f7f8"\n'),
    ('offline/plasmoids/org.kde.mac-tahoe-liquid-kde.launcher/contents/ui/CategoryPill.qml', 'light Launchpad and Spotlight',
     '    readonly property color baseFill: Qt.rgba(1, 1, 1, selected ? 0.16 : 0.06)\n',
     '    readonly property color baseFill: light ? Qt.rgba(1, 1, 1, selected ? 0.85 : 0.42)\n                                            : Qt.rgba(1, 1, 1, selected ? 0.16 : 0.06)\n'),
    ('offline/plasmoids/org.kde.mac-tahoe-liquid-kde.launcher/contents/ui/CategoryPill.qml', 'light Launchpad and Spotlight',
     '        border.color: Qt.rgba(1, 1, 1, pill.visualFocus ? 0.5 : pill.selected ? 0.18 : 0.08)\n',
     '        border.color: pill.light ? Qt.rgba(1, 1, 1, pill.visualFocus ? 0.95 : 0.7)\n                                 : Qt.rgba(1, 1, 1, pill.visualFocus ? 0.5 : pill.selected ? 0.18 : 0.08)\n'),
    ('offline/plasmoids/org.kde.mac-tahoe-liquid-kde.launcher/contents/ui/CategoryPill.qml', 'light Launchpad and Spotlight',
     '            color: "white"\n            opacity: pill.down ? 0.14 : pill.hovered ? 0.08 : 0\n',
     '            color: pill.light ? "black" : "white"\n            opacity: pill.light ? (pill.down ? 0.08 : pill.hovered ? 0.04 : 0) : pill.down ? 0.14 : pill.hovered ? 0.08 : 0\n'),
    ('offline/plasmoids/org.kde.mac-tahoe-liquid-kde.launcher/contents/ui/MainView.qml', 'light Launchpad and Spotlight',
     '        const saved = isDarkTheme ? settings.darkOpacity : settings.lightOpacity;\n        return LauncherGlass.base(saved);\n',
     '        if (!isDarkTheme) return LauncherGlass.lightFill;\n        return LauncherGlass.base(settings.darkOpacity);\n'),
    ('offline/plasmoids/org.kde.mac-tahoe-liquid-kde.launcher/contents/ui/MainView.qml', 'light Launchpad and Spotlight',
     '\treadonly property color textColor: "#f7f7f8"\n',
     '\treadonly property color textColor: lightSurface ? "#1d1d1f" : "#f7f7f8"\n'),
    ('offline/plasmoids/org.kde.mac-tahoe-liquid-kde.launcher/contents/ui/MainView.qml', 'light Launchpad and Spotlight',
     '\tproperty color contrastBgColor: Qt.rgba(1, 1, 1, 0.12)\n',
     '\tproperty color contrastBgColor: lightSurface ? Qt.rgba(0, 0, 0, 0.08) : Qt.rgba(1, 1, 1, 0.12)\n'),
    ('offline/plasmoids/org.kde.mac-tahoe-liquid-kde.launcher/contents/ui/MenuButton.qml', 'light Launchpad and Spotlight',
     '    readonly property color foregroundColor: "white"\n',
     '    readonly property color foregroundColor: Kirigami.Theme.backgroundColor.hslLightness >= 0.5 ? "#3c3c43" : "white"\n'),
    ('offline/plasmoids/org.kde.mac-tahoe-liquid-kde.launcher/contents/ui/MenuRepresentation.qml', 'light Launchpad and Spotlight',
     'import org.kde.plasma.plasmoid\nimport org.kde.kirigami as Kirigami\n',
     'import org.kde.plasma.plasmoid\nimport "js/LauncherGlass.js" as LauncherGlass\nimport org.kde.kirigami as Kirigami\n'),
    ('offline/plasmoids/org.kde.mac-tahoe-liquid-kde.launcher/contents/ui/MenuRepresentation.qml', 'light Launchpad and Spotlight',
     '        }\n\n',
     "        }\n        // MangoOS: Light mode is bright frosted glass (macOS 26's Launchpad),\n        // not the dark glass Tahoe draws in both modes.\n        Rectangle {\n            parent: root.contentItem\n            anchors.fill: parent\n            z: -1\n            visible: main.lightSurface\n            radius: LauncherGlass.lightRadius\n            color: LauncherGlass.lightFill\n            border.width: 1\n            border.color: Qt.rgba(1, 1, 1, 0.55)\n        }\n\n"),
    ('offline/plasmoids/org.kde.mac-tahoe-liquid-kde.launcher/contents/ui/SearchEmptyState.qml', 'light Launchpad and Spotlight',
     'import QtQuick\nimport QtQuick.Controls.impl as ControlsImpl\n',
     'import QtQuick\nimport org.kde.kirigami as Kirigami\nimport QtQuick.Controls.impl as ControlsImpl\n'),
    ('offline/plasmoids/org.kde.mac-tahoe-liquid-kde.launcher/contents/ui/SearchEmptyState.qml', 'light Launchpad and Spotlight',
     '    property color ink: "#f7f7f8"\n',
     '    property color ink: Kirigami.Theme.backgroundColor.hslLightness >= 0.5 ? "#3c3c43" : "#f7f7f8"\n'),
    ('offline/plasmoids/org.kde.mac-tahoe-liquid-kde.launcher/contents/ui/SectionBackButton.qml', 'light Launchpad and Spotlight',
     'import QtQuick\nimport QtQuick.Controls as Controls\n',
     'import QtQuick\nimport org.kde.kirigami as Kirigami\nimport QtQuick.Controls as Controls\n'),
    ('offline/plasmoids/org.kde.mac-tahoe-liquid-kde.launcher/contents/ui/SectionBackButton.qml', 'light Launchpad and Spotlight',
     '            source: button.source\n            color: "white"\n            opacity: (1 - button.arrowOpacity) * button.iconOpacity\n',
     '            source: button.source\n            color: Kirigami.Theme.backgroundColor.hslLightness >= 0.5 ? "#3c3c43" : "white"\n            opacity: (1 - button.arrowOpacity) * button.iconOpacity\n'),
    ('offline/plasmoids/org.kde.mac-tahoe-liquid-kde.launcher/contents/ui/SectionBackButton.qml', 'light Launchpad and Spotlight',
     '            name: Qt.application.layoutDirection === Qt.RightToLeft ? "go-next-symbolic" : "go-previous-symbolic"\n            color: "white"\n            opacity: button.arrowOpacity\n',
     '            name: Qt.application.layoutDirection === Qt.RightToLeft ? "go-next-symbolic" : "go-previous-symbolic"\n            color: Kirigami.Theme.backgroundColor.hslLightness >= 0.5 ? "#3c3c43" : "white"\n            opacity: button.arrowOpacity\n'),
    ('offline/plasmoids/org.kde.mac-tahoe-liquid-kde.launcher/contents/ui/SpotlightWindow.qml', 'light Launchpad and Spotlight',
     '    readonly property color ink: "#f7f7f8"\n',
     '    // MangoOS: Light mode is bright glass with dark ink, like macOS 26.\n    readonly property color ink: dark ? "#f7f7f8" : "#1d1d1f"\n    readonly property color glyph: dark ? "white" : "#3c3c43"\n    readonly property color rimIdle: dark ? "#30ffffff" : "#b3ffffff"\n    readonly property color rimHover: dark ? "#58ffffff" : "#f2ffffff"\n'),
    ('offline/plasmoids/org.kde.mac-tahoe-liquid-kde.launcher/contents/ui/SpotlightWindow.qml', 'light Launchpad and Spotlight',
     '            property color rim: hovered ? "#58ffffff" : "#30ffffff"\n',
     '            property color rim: hovered ? popup.rimHover : popup.rimIdle\n'),
    ('offline/plasmoids/org.kde.mac-tahoe-liquid-kde.launcher/contents/ui/SpotlightWindow.qml', 'light Launchpad and Spotlight',
     '            readonly property color fill: LauncherGlass.base(savedOpacity)\n',
     '            readonly property color fill: popup.dark ? LauncherGlass.base(savedOpacity) : LauncherGlass.lightFill\n'),
    ('offline/plasmoids/org.kde.mac-tahoe-liquid-kde.launcher/contents/ui/SpotlightWindow.qml', 'light Launchpad and Spotlight',
     '            surfaceGradient: popup.siriSurface ? siriInputGlass : popup.modeButtons ? inputGlass : null\n',
     '            surfaceGradient: popup.siriSurface ? siriInputGlass : popup.modeButtons && popup.dark ? inputGlass : null\n'),
    ('offline/plasmoids/org.kde.mac-tahoe-liquid-kde.launcher/contents/ui/SpotlightWindow.qml', 'light Launchpad and Spotlight',
     '                        color: "white"; opacity: (index + 1) / 8\n',
     '                        color: popup.glyph; opacity: (index + 1) / 8\n'),
    ('offline/plasmoids/org.kde.mac-tahoe-liquid-kde.launcher/contents/ui/SpotlightWindow.qml', 'light Launchpad and Spotlight',
     '                    : hovered ? "#58ffffff" : "#30ffffff"\n',
     '                    : hovered ? popup.rimHover : popup.rimIdle\n'),
    ('offline/plasmoids/org.kde.mac-tahoe-liquid-kde.launcher/contents/ui/SpotlightWindow.qml', 'light Launchpad and Spotlight',
     '                    source: popup.icons[button.index]\n                    color: "white"\n                }\n',
     '                    source: popup.icons[button.index]\n                    color: popup.glyph\n                }\n'),
    ('offline/plasmoids/org.kde.mac-tahoe-liquid-kde.launcher/contents/ui/SpotlightWindow.qml', 'light Launchpad and Spotlight',
     '                placeholderTextColor: "#dadddf"\n',
     '                placeholderTextColor: popup.dark ? "#dadddf" : "#8e8e93"\n'),
    ('offline/plasmoids/org.kde.mac-tahoe-liquid-kde.launcher/contents/ui/SpotlightWindow.qml', 'light Launchpad and Spotlight',
     '                color: "white"; opacity: popup.pageReveal.progress * (askPointer.hovered ? 1 : .85)\n',
     '                color: popup.glyph; opacity: popup.pageReveal.progress * (askPointer.hovered ? 1 : .85)\n'),
    ('offline/plasmoids/org.kde.mac-tahoe-liquid-kde.launcher/contents/ui/SpotlightWindow.qml', 'light Launchpad and Spotlight',
     '                        color: "white"\n',
     '                        color: popup.glyph\n'),
    ('offline/plasmoids/org.kde.mac-tahoe-liquid-kde.launcher/contents/ui/SpotlightWindow.qml', 'light Launchpad and Spotlight',
     '                                source: popup.icons[index]; color: "white"\n',
     '                                source: popup.icons[index]; color: popup.glyph\n'),
    ('offline/plasmoids/org.kde.mac-tahoe-liquid-kde.launcher/contents/ui/SpotlightWindow.qml', 'light Launchpad and Spotlight',
     '                    SearchLabel { anchors.right: parent.right; anchors.rightMargin: 28; anchors.verticalCenter: parent.verticalCenter; color: "#bbbcc0"; text: "⌘" + (index + 1) }\n',
     '                    SearchLabel { anchors.right: parent.right; anchors.rightMargin: 28; anchors.verticalCenter: parent.verticalCenter; color: popup.dark ? "#bbbcc0" : "#8e8e93"; text: "⌘" + (index + 1) }\n'),
    ('offline/plasmoids/org.kde.mac-tahoe-liquid-kde.launcher/contents/ui/SpotlightWindow.qml', 'light Launchpad and Spotlight',
     '                Rectangle { visible: parent.suggestions.length > 0; width: parent.width; height: 1; color: "#30ffffff" }\n',
     '                Rectangle { visible: parent.suggestions.length > 0; width: parent.width; height: 1; color: popup.dark ? "#30ffffff" : Qt.rgba(0, 0, 0, 0.1) }\n'),
    ('offline/plasmoids/org.kde.mac-tahoe-liquid-kde.launcher/contents/ui/SpotlightWindow.qml', 'light Launchpad and Spotlight',
     '            contentItem: ControlsImpl.IconImage { name: "window-close-symbolic"; color: "white"; sourceSize: Qt.size(16, 16); fillMode: Image.Pad }\n',
     '            contentItem: ControlsImpl.IconImage { name: "window-close-symbolic"; color: popup.glyph; sourceSize: Qt.size(16, 16); fillMode: Image.Pad }\n'),
    ('offline/plasmoids/org.kde.mac-tahoe-liquid-kde.launcher/contents/ui/TahoeOptionsMenu.qml', 'light Launchpad and Spotlight',
     'import QtQuick\nimport "../../../org.kde.mac-tahoe-liquid-kde.controlcenter/contents/ui" as Controls\n',
     'import QtQuick\nimport org.kde.kirigami as Kirigami\nimport "../../../org.kde.mac-tahoe-liquid-kde.controlcenter/contents/ui" as Controls\n'),
    ('offline/plasmoids/org.kde.mac-tahoe-liquid-kde.launcher/contents/ui/TahoeOptionsMenu.qml', 'light Launchpad and Spotlight',
     '    checkColor: "white"\n',
     '    checkColor: Kirigami.Theme.backgroundColor.hslLightness >= 0.5 ? "#1d1d1f" : "white"\n'),
    ('offline/plasmoids/org.kde.mac-tahoe-liquid-kde.launcher/contents/ui/js/LauncherGlass.js', 'light Launchpad and Spotlight',
     '// Matches the launcher SVG frame paint. KWin tints the blurred backdrop itself.\nfunction base(opacity) {\n',
     "// Matches the launcher SVG frame paint. KWin tints the blurred backdrop itself.\n// MangoOS: Light mode's frosted fill and its corners (the glass's own).\nvar lightFill = Qt.rgba(1, 1, 1, 0.62);\nvar lightRadius = 26;\n\nfunction base(opacity) {\n"),
    # Tinted icons: Tahoe gives only a few hand-made icons (Finder, Launchpad,
    # Firefox...) translucent tinted glass; every other app was painted on an
    # opaque block of the accent colour. Give them all Finder's glass plate,
    # light and dark, and keep its transparency (build.sh regenerates the
    # Tinted sets with these).
    ("scripts/icon_materials.py", "Tinted icons: one glass plate for every app",
     "    plate = paint(background, plate_low, plate_high,\n                           opacity=.60 if clear else 1)\n",
     "    if clear:\n        plate = paint(background, plate_low, plate_high, opacity=.60)\n    else:\n"
     "        # MangoOS: every Tinted icon sits on the same translucent tinted glass\n"
     "        # as Finder (macOS 26), not an opaque block of the accent colour.\n"
     "        # Linear in the accent, so one shared Tinted file can take any colour.\n"
     "        # Dark mode: macOS 26's dark Tinted tile is the same deep glass for\n"
     "        # every colour; only the glyph takes the accent.\n"
     "        base, plate_opacity = ((5, 25, 40), .75) if dark else (_blend((0, 0, 0), tint, .5), .85)\n"
     "        plate = paint(background, _blend(base, (0, 0, 0), .07), _blend(base, (255, 255, 255), .08 if dark else .045),\n"
     "                      opacity=plate_opacity)\n"),
    ("scripts/icon_materials.py", "Tinted icons: Finder-like artwork in light mode",
     "        foreground = paint(lifted if dark else artwork,\n"
     "                                    low if dark or clear else mix(material.relief_tint * .4375, 255), high)\n",
     "        if dark or clear:\n            foreground = paint(lifted if dark else artwork, low, high)\n        else:\n"
     "            # MangoOS: like Finder, deep tint where the artwork is dark and\n"
     "            # near-white where it is light, not a pale wash over the plate.\n"
     "            foreground = paint(artwork, _blend((0, 0, 0), tint, .55), _blend(tint, (255, 255, 255), .9))\n"),
    # Dark Tinted, measured from macOS 26: hand-made icons (Finder,
    # Launchpad...) get the same deep navy glass, and the glyphs glow with
    # an almost pure accent.
    ("scripts/icon_materials.py", "Tinted icons: macOS 26 dark glass",
     "        plate = _blend(black, tint, .095)\n        opacity = .83\n        ink = _blend(tint, white, .26)\n",
     "        # MangoOS: macOS 26's dark Tinted tile is the same dark glass for\n"
     "        # every colour; only the glyph takes the accent, nearly pure.\n"
     "        plate = (5, 25, 40)\n        opacity = .75\n        ink = _blend(tint, white, .12)\n"),
    ("scripts/icon_materials.py", "Tinted icons: macOS 26 dark glass",
     "        low, high = mix(.30), mix(.78, 255)\n",
     "        low, high = mix(.30), mix(.9, 255)\n"),
    # Some icons are one picture with no tile layer: Tahoe's Roblox (which
    # Sober uses), and the icons people add from macOSicons. Tinted painted
    # them as an opaque block of the accent. Split them at their plain tile
    # (for added pictures, a coloured or gradient tile too) so they get the
    # same glass as the rest.
    ("scripts/icon_materials.py", 'Tinted icons: picture icons get the glass too',
     '    if background is None or artwork is None:\n        # No background layer exists.',
     '    if (background is None or artwork is None) and not clear:\n        # MangoOS: a single-bitmap icon (Roblox...) still has a plain tile, so\n        # split it there and give it the same glass plate as every other app.\n        if "plate_split" not in cache:\n            if shape is not None and classification in ("light-plate", "dark-plate"):\n                cache["plate_split"] = _split_neutral_plate(image, shape)\n            elif image.info.get("bitmap_source"):\n                cache["plate_split"] = _split_colored_plate(image)\n            else:\n                cache["plate_split"] = None\n        if cache["plate_split"] is not None:\n            background, artwork = cache["plate_split"]\n    if background is None or artwork is None:\n        # No background layer exists.'),
    ("scripts/icon_materials.py", 'Tinted icons: picture icons get the glass too',
     'def dark_foreground(artwork: Image.Image) -> Image.Image:',
     'def _split_neutral_plate(image: Image.Image, coarse: Image.Image) -> tuple[Image.Image, Image.Image]:\n    """MangoOS: separate a bitmap icon\'s plain tile from its glyph at full size."""\n    rgb = image.convert("RGB")\n    r, g, b = rgb.split()\n    spread = ImageChops.subtract(ImageChops.lighter(ImageChops.lighter(r, g), b),\n                                 ImageChops.darker(ImageChops.darker(r, g), b))\n    neutral = spread.point(lambda v: 255 if v < 22 else 0)\n    grey = ImageOps.grayscale(rgb)\n    sure = coarse.point(lambda v: 255 if v > 250 else 0)\n    histogram = grey.histogram(mask=sure)\n    total = sum(histogram)\n    running, lower, upper = 0, 0, 255\n    for value, count in enumerate(histogram):\n        running += count\n        if running <= total * .01:\n            lower = value\n        if running < total * .99:\n            upper = value + 1\n    lower, upper = max(0, lower - 15), min(255, upper + 15)\n    in_range = grey.point(lambda v: 255 if lower <= v <= upper else 0)\n    reach = coarse.point(lambda v: 255 if v > 0 else 0).filter(\n        ImageFilter.MaxFilter(max(3, image.width // 32 * 2 + 1)))\n    plate = ImageChops.multiply(ImageChops.multiply(neutral, in_range), reach)\n    alpha = image.getchannel("A")\n    artwork = image.copy()\n    artwork.putalpha(ImageChops.multiply(alpha, ImageOps.invert(plate)))\n    background = Image.new("RGBA", image.size, (128, 128, 128, 0))\n    background.putalpha(alpha)\n    return background, artwork\n\n\ndef _split_colored_plate(image: Image.Image):\n    """MangoOS: separate a coloured (or top-to-bottom gradient) bitmap tile.\n\n    The tile\'s colour is read row by row from a band just inside its edge,\n    and only tile-coloured pixels joined to that band count as the tile.\n    """\n    size = image.width\n    alpha = image.getchannel("A")\n    tile = alpha.point(lambda v: 255 if v > 200 else 0)\n    box = tile.getbbox()\n    if box is None or (box[2] - box[0]) < size * .6:\n        return None\n    inset = max(2, size // 40)\n    band = ImageChops.subtract(minimum_filter(tile, inset * 2 + 1), minimum_filter(tile, inset * 5 + 1))\n    rgb = image.convert("RGB")\n    pixels, band_pixels = rgb.load(), band.load()\n    rows = []\n    for y in range(size):\n        found = [pixels[x, y] for x in range(size) if band_pixels[x, y]]\n        if found:\n            found.sort(key=sum)\n            rows.append(found[len(found) // 2])\n        else:\n            rows.append(None)\n    known = [y for y, colour in enumerate(rows) if colour is not None]\n    if len(known) < size * .5:\n        return None\n    # One smooth top-to-bottom gradient: rows where the picture touches the\n    # edge must not streak the tile. Refit without the rows that disagree.\n    use = known\n    for _ in range(3):\n        fit = []\n        for channel in range(3):\n            n = len(use)\n            mean_y = sum(use) / n\n            mean_c = sum(rows[y][channel] for y in use) / n\n            spread_y = sum((y - mean_y) ** 2 for y in use) or 1\n            slope = sum((y - mean_y) * (rows[y][channel] - mean_c) for y in use) / spread_y\n            fit.append((mean_c - slope * mean_y, slope))\n        model = [tuple(round(a + b * y) for a, b in fit) for y in range(size)]\n        kept = [y for y in known if max(abs(p - q) for p, q in zip(rows[y], model[y])) < 30]\n        if len(kept) < len(known) * .5:\n            return None\n        use = kept\n    rows = [tuple(max(0, min(255, v)) for v in colour) for colour in model]\n    # The band must itself be one tile colour, not a busy picture.\n    spread = [max(abs(a - b) for a, b in zip(pixels[x, y], rows[y]))\n              for y in range(0, size, 4) for x in range(0, size, 4) if band_pixels[x, y]]\n    if not spread or sum(v < 40 for v in spread) < len(spread) * .65:\n        return None\n    reference = Image.new("RGB", (1, size))\n    reference.putdata(rows)\n    reference = reference.resize((size, size), Image.Resampling.NEAREST)\n    difference = ImageChops.difference(rgb, reference)\n    r, g, b = difference.split()\n    close = ImageChops.lighter(ImageChops.lighter(r, g), b).point(lambda v: 255 if v < 40 else 0)\n    close = ImageChops.multiply(close, tile)\n    # Keep only tile colour reachable from the band (not matching glyph bits).\n    probe = close.resize((96, 96), Image.Resampling.BOX).point(lambda v: 255 if v > 160 else 0)\n    seeds = band.resize((96, 96), Image.Resampling.BOX).point(lambda v: 255 if v > 160 else 0)\n    probe_pixels, seed_pixels = probe.load(), seeds.load()\n    queue = deque((x, y) for y in range(96) for x in range(96) if seed_pixels[x, y] and probe_pixels[x, y])\n    reach = Image.new("L", (96, 96))\n    reach_pixels = reach.load()\n    while queue:\n        x, y = queue.popleft()\n        if not (0 <= x < 96 and 0 <= y < 96) or reach_pixels[x, y] or not probe_pixels[x, y]:\n            continue\n        reach_pixels[x, y] = 255\n        queue.extend(((x-1, y), (x+1, y), (x, y-1), (x, y+1)))\n    reach = reach.resize((size, size), Image.Resampling.BILINEAR).filter(ImageFilter.MaxFilter(5))\n    plate = ImageChops.multiply(close, reach.point(lambda v: 255 if v > 0 else 0))\n    area = sum(tile.histogram()[1:])\n    covered = sum(plate.histogram()[128:])\n    if not .25 < covered / max(area, 1) < .97:\n        return None\n    artwork = image.copy()\n    artwork.putalpha(ImageChops.multiply(alpha, ImageOps.invert(plate)))\n    background = Image.new("RGBA", image.size, (128, 128, 128, 0))\n    background.putalpha(alpha)\n    return background, artwork\n\n\ndef dark_foreground(artwork: Image.Image) -> Image.Image:'),
    ("scripts/icon_materials.py", 'Tinted icons: picture icons get the glass too',
     '    image.info["artwork_name"] = source.resolve().stem\n',
     '    image.info["artwork_name"] = source.resolve().stem\n    # MangoOS: icons added as pictures (macOSicons downloads) have no layers.\n    image.info["bitmap_source"] = source.suffix.lower() == ".png"\n'),
    ("scripts/icon_materials.py", "Tinted icons: keep the plate translucent",
     "    result.putalpha(ImageChops.darker(result.getchannel(\"A\"), original_alpha) if clear else original_alpha)\n",
     "    # MangoOS: Tinted keeps its translucent plate too, as Clear does.\n"
     "    result.putalpha(ImageChops.darker(result.getchannel(\"A\"), original_alpha))\n"),
]


OVERRIDES = pathlib.Path(__file__).resolve().parent / "tahoe-overrides"


def apply_overrides(root: pathlib.Path) -> None:
    """Copy MangoOS's replacement files (tahoe-overrides/, laid out like
    Tahoe's src/) over the checkout, for changes too large for a snippet."""
    if not OVERRIDES.is_dir():
        return
    for source in sorted(OVERRIDES.rglob("*")):
        if not source.is_file():
            continue
        target = root / source.relative_to(OVERRIDES)
        data = source.read_bytes()
        if target.is_file() and target.read_bytes() == data:
            continue
        target.parent.mkdir(parents=True, exist_ok=True)
        target.write_bytes(data)
        print(f"==> Replaced: {source.relative_to(OVERRIDES)}")


# Tahoe's tools live in ~/.local/bin for a per-user install; MangoOS installs
# them system-wide (/usr/bin). These rewrites, applied across Tahoe's widgets
# and scripts, find the system copy first and fall back to the home one, so
# both kinds of install keep working.
REWRITES = [
    # Widgets running Tahoe's settings app by its home path.
    ((".qml", ".js"), "$HOME/.local/bin/mac-tahoe-settings",
     "$(command -v mac-tahoe-settings || echo $HOME/.local/bin/mac-tahoe-settings)"),
    # ...and their "Settings…" items open MangoOS's System Settings instead
    # (mangoos-settings-open picks the page; Tahoe's app if it's missing).
    ((".qml", ".js"), "command -v mac-tahoe-settings || echo $HOME/.local/bin/mac-tahoe-settings",
     "command -v mangoos-settings-open || command -v mac-tahoe-settings || echo $HOME/.local/bin/mac-tahoe-settings"),
    # Python helpers looking for the theme switcher in the home folder.
    ((".py",), 'Path.home() / ".local/bin/mac-tahoe-theme-switch"',
     '(Path("/usr/bin/mac-tahoe-theme-switch") if Path("/usr/bin/mac-tahoe-theme-switch").exists() '
     'else Path.home() / ".local/bin/mac-tahoe-theme-switch")'),
    ((".py",), 'home / ".local/bin/mac-tahoe-theme-switch"',
     '(Path("/usr/bin/mac-tahoe-theme-switch") if Path("/usr/bin/mac-tahoe-theme-switch").exists() '
     'else home / ".local/bin/mac-tahoe-theme-switch")'),
]


def apply_rewrites(root: pathlib.Path) -> None:
    for suffixes, old, new in REWRITES:
        count = 0
        for path in root.rglob("*"):
            if not path.is_file() or path.suffix not in suffixes or path.is_symlink():
                continue
            try:
                text = path.read_text()
            except UnicodeDecodeError:
                continue
            if old in text and new not in text:
                path.write_text(text.replace(old, new))
                count += 1
        print(f"==> Rewrote {count} file(s): {old}")


def main() -> int:
    root = pathlib.Path(sys.argv[1])
    apply_overrides(root)
    apply_rewrites(root)
    for name, label, old, new in PATCHES:
        path = root / name
        text = path.read_text()
        if new in text:
            continue
        if old not in text:
            print(f"MangoOS: could not apply patch '{label}' to {name}", file=sys.stderr)
            return 1
        path.write_text(text.replace(old, new, 1))
        print(f"==> Patched installer: {label}")
    return 0


if __name__ == "__main__":
    sys.exit(main())
