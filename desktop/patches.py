#!/usr/bin/env python3
"""MangoOS's patches to the Tahoe installer checkout (src/ folder).

Usage: patches.py <checkout>/src

Each patch replaces one exact snippet. Patches are idempotent: an already
applied patch is skipped, and a snippet that no longer exists (e.g. after a
Tahoe update) stops the install with a clear message instead of guessing.
"""
import pathlib
import sys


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
    # kde-gtk-config now writes GTK 4's gtk.css as two imports (colors and
    # window geometry); Tahoe recognised only the colors one, took the file
    # for the user's own CSS and left libadwaita apps (Bazaar) without its
    # window buttons.
    ("scripts/theme_switch.py", "GTK 4: KDE's two-import gtk.css is replaceable",
     "    import_line = \"@import 'colors.css';\"\n    if text == import_line:\n        return True\n",
     "    import_line = \"@import 'colors.css';\"\n"
     "    # MangoOS: newer kde-gtk-config also imports its window geometry.\n"
     "    text = \"\\n\".join(line for line in text.splitlines()\n"
     "                     if line.strip() != \"@import 'kde_window_geometry.css';\").strip()\n"
     "    if text == import_line:\n        return True\n"),
    # libadwaita gives each window button's picture a 30 px box, so Bazaar
    # and other libadwaita apps had their traffic lights spread far apart.
    # Keep the pictures at their 16 px, as KWin's buttons are spaced.
    ("scripts/steps/gtk.py", "GTK 4: traffic lights spaced as KWin's",
     "                compatible = gtk4_compatible_css(source) + sidebar_css\n",
     "                compatible = gtk4_compatible_css(source) + sidebar_css\n"
     "                # MangoOS: libadwaita boxes the button pictures at 30 px.\n"
     "                compatible = compatible.replace(\n"
     "                    \"headerbar windowcontrols button > image {\\n  padding: 0;\\n\",\n"
     "                    \"headerbar windowcontrols button > image {\\n  min-width: 0;\\n\"\n"
     "                    \"  min-height: 0;\\n  padding: 0;\\n\")\n"),
    # Golden Gate's glossy traffic lights are MangoOS's default window buttons
    # (Settings > Appearance > Window buttons: Glassy). A Flat choice saved in
    # Settings still wins; this is only the fallback when nothing is saved.
    ("scripts/theme_switch.py", "Golden Gate window buttons by default",
     '    return "glassy" if default_wallpaper() == "MacGoldenGate" else "flat"\n',
     '    return "glassy"   # MangoOS: Golden Gate buttons unless Flat is chosen\n'),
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
     '    for k, v in data.items():\n        if k in DEFAULT_FEATURES or k == "firefox_swipe":\n            out[k] = v\n    return out\n',
     '    for k, v in data.items():\n        if k in DEFAULT_FEATURES or k == "firefox_swipe":\n            out[k] = v\n'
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

    # macOS shows an app's own app menu under its bold name. Qt apps such as
    # MangoOS's Pantry export it as a first menu titled with the app's name;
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
    # The desktop's File menu (and its fallback folder window) name Pantry.
    ('offline/plasmoids/org.kde.mac.tahoe.liquid.globalmenu/appmenumodel.cpp', "Pantry in the File menu",
     '    auto *window = file->addAction(i18n("New Finder Window"));\n',
     '    auto *window = file->addAction(i18n("New Pantry Window"));  // MangoOS\n'),
    ('offline/plasmoids/org.kde.mac.tahoe.liquid.globalmenu/appmenumodel.cpp', "Pantry folder window title",
     '    auto *browser = new QFileDialog(nullptr, i18n("Finder"));\n',
     '    auto *browser = new QFileDialog(nullptr, i18n("Pantry"));  // MangoOS\n'),
    # The app's own name menu leaves the menu list: Tahoe 0.108 builds rows,
    # data, updates and activation from presentationActions().
    # MangoOS's file manager is Pantry: the menu bar names it so on the
    # desktop and over file windows.
    ("offline/plasmoids/org.kde.mac.tahoe.liquid.globalmenu/appmenumodel.cpp", "menu bar says Pantry",
     '        return showingFinder() ? i18n("Finder") : QString();\n'
     '    if (isFilesWindow(idx)) return i18n("Finder");\n',
     '        return showingFinder() ? QStringLiteral("Pantry") : QString();  // MangoOS\n'
     '    if (isFilesWindow(idx)) return QStringLiteral("Pantry");\n'),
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
    # Notification Center's heading is 17 pt on macOS 26 (measured), not 18.
    ("offline/plasmoids/org.kde.mac-tahoe-liquid-kde.controlcenter/contents/ui/NotificationsView.qml", "Notification Center heading size",
     '            font.family: "SF Pro Display"; font.pixelSize: 18; font.weight: Font.DemiBold\n',
     '            font.family: "SF Pro Display"; font.pixelSize: view.standalone ? 17 : 18; font.weight: Font.DemiBold  // MangoOS\n'),
    # macOS notifications show their title and text, not the app's name above
    # them; the name stands in only for a notification without a title.
    ("offline/plasmoids/org.kde.mac-tahoe-liquid-kde.controlcenter/contents/ui/NotificationCard.qml", "no app name above the title",
     '                    objectName: "notificationApplicationName"\n'
     '                    Layout.fillWidth: true\n'
     '                    text: /^discord$/i.test(row.model.applicationName || "") ? "Discord" : row.model.applicationName || ""\n'
     '                    visible: text.length > 0\n',
     '                    objectName: "notificationApplicationName"\n'
     '                    Layout.fillWidth: true\n'
     '                    text: /^discord$/i.test(row.model.applicationName || "") ? "Discord" : row.model.applicationName || ""\n'
     '                    visible: text.length > 0 && !(row.model.summary || "").length  // MangoOS\n'),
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
    # their own frame too (Pantry, System Settings), so they get one smooth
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
    # MangoOS: windows, menus and pop-ups all open the same way (mangoos_open).
    # Control Center opens as in Tahoe's README: Tahoe's own tile zoom (each
    # tile from 108% about its centre, rims and glass fading in), with the
    # panel fading in over the zoom's first 120 ms so it never pops in whole.
    # It closes the same way in reverse: the panel (glass included) grows a
    # little and fades out in KWin, instead of vanishing.
    ('offline/kwin-effects/controlcenter-transition/contents/code/main.js', 'Launchpad opens like every window',
     '    effect.grab(w, role, true);\n    if (w.caption === "mttkde-apps") return;\n',
     '    // MangoOS: Launchpad opens like every window (mangoos_open), and closes at once.\n    if (w.caption === "mttkde-apps") {\n        if (!opening) effect.grab(w, role, true);\n        return;\n    }\n    effect.grab(w, role, true);\n'),
    ('offline/kwin-effects/controlcenter-transition/contents/code/main.js', 'Control Center fades in as it opens',
     '    w.setData(GLASS_REVEAL_ROLE, animationTime(220));\n}\n',
     '    w.setData(GLASS_REVEAL_ROLE, animationTime(220));\n'
     '    // MangoOS: the panel fades in over the first part of its tile zoom, so\n'
     '    // it never pops in whole on the first frame.\n'
     '    const fadeIn = animationTime(120);\n'
     '    if (fadeIn && !effects.hasActiveFullScreenEffect)\n'
     '        animate({window: w, type: Effect.Opacity, duration: fadeIn, curve: QEasingCurve.OutSine, from: 0.0, to: 1.0});\n}\n'),
    ('offline/kwin-effects/controlcenter-transition/contents/code/main.js', 'Control Center fades out as it closes',
     '    if (!isPanel(w)) return;\n    effect.grab(w, Effect.WindowClosedGrabRole, true);\n}\n',
     '    if (!isPanel(w)) return;\n    effect.grab(w, Effect.WindowClosedGrabRole, true);\n    panelClose(w);\n}\n\n'
     '// MangoOS: Control Center closes like its tiles open, in reverse: it grows a\n'
     '// little about the panel (not its transparent shadow margin) and fades out,\n'
     '// glass included.\n'
     'const PANEL_CLOSE_SCALE = 1.05;\n'
     'const PANEL_SHADOW = 170;   // the shadow margin is on the panel\'s left and below it\n'
     'function panelClose(w) {\n'
     '    if (effects.hasActiveFullScreenEffect || w.skipsCloseAnimation) return;\n'
     '    const duration = animationTime(200);\n'
     '    if (!duration) return;\n'
     '    const shift = {value1: (1 - PANEL_CLOSE_SCALE) * PANEL_SHADOW / 2, value2: -(1 - PANEL_CLOSE_SCALE) * PANEL_SHADOW / 2};\n'
     '    w.setData(Effect.WindowForceBlurRole, true);\n'
     '    animate({window: w, duration: duration, keepAlive: true, curve: QEasingCurve.OutCubic,\n'
     '        animations: [{type: Effect.Scale, from: 1.0, to: PANEL_CLOSE_SCALE},\n'
     '                     {type: Effect.Translation, from: {value1: 0, value2: 0}, to: shift},\n'
     '                     {type: Effect.Opacity, from: 1.0, to: 0.0}]});\n}\n'),
    # Control Center's sliders (Display, Sound and the like in their detailed
    # views): macOS 26's 33 x 21 knob on a 7.5-point track, and while held the same Liquid Glass
    # bubble as System Settings' sliders (apps/system-settings/qml/MacSliderBar.qml).
    ('offline/plasmoids/org.kde.mac-tahoe-liquid-kde.controlcenter/contents/ui/GlassSlider.qml', 'Control Center slider glass (import)',
     'import QtQuick\nimport QtQuick.Controls as Controls\n',
     'import QtQuick\nimport QtQuick.Controls as Controls\nimport QtQuick.Shapes\n'),
    ('offline/plasmoids/org.kde.mac-tahoe-liquid-kde.controlcenter/contents/ui/GlassSlider.qml', 'Control Center slider glass',
     '    handle: Item {\n        objectName: "glassSliderHandle"\n        implicitWidth: 30\n        implicitHeight: 20\n        x: control.leftPadding + control.visualPosition * (control.availableWidth - width)\n        y: control.topPadding + (control.availableHeight - height) / 2\n        Item {\n            objectName: "glassSliderThumb"\n            anchors.centerIn: parent\n            width: 20\n            height: 16\n            visible: !control.compact || control.hovered || control.pressed || control.visualFocus\n            scale: control.activeFocus || control.pressed ? 1.10 : 1\n',
     '    handle: Item {\n        objectName: "glassSliderHandle"\n        // MangoOS: macOS 26\'s Control Center knob is 33 x 21 points.\n        implicitWidth: 33\n        implicitHeight: 21\n        x: control.leftPadding + control.visualPosition * (control.availableWidth - width)\n        y: control.topPadding + (control.availableHeight - height) / 2\n        // MangoOS: held, the knob turns into Liquid Glass, as in macOS 26\n        // (measured off macOS 26\'s Control Center > Display): a clear\n        // 41 x 26 capsule with a one-point lit rim (sky blue along the top,\n        // dimmer grey to the lower right), a dark hairline outside it and a\n        // faint frost inside, the track showing through. It grows with a\n        // little spring and settles back when let go.\n        property real held: control.pressed ? 1 : 0\n        Behavior on held {\n            NumberAnimation {\n                duration: control.pressed ? 220 : 260\n                easing.type: control.pressed ? Easing.OutBack : Easing.OutCubic\n                easing.overshoot: 1.6\n            }\n        }\n        Item {\n            id: mangoGlass\n            readonly property real w: 33 + (41 - 33) * parent.held\n            readonly property real h: 21 + (26 - 21) * parent.held\n            readonly property real r: h / 2\n            function capsule(x, y, w, h) {\n                const r = Math.min(w, h) / 2;\n                return `M ${x + r} ${y} H ${x + w - r} A ${r} ${r} 0 0 1 ${x + w - r} ${y + h}`\n                     + ` H ${x + r} A ${r} ${r} 0 0 1 ${x + r} ${y} Z`;\n            }\n            x: (parent.width - w) / 2; y: (parent.height - h) / 2\n            width: w; height: h\n            z: 1\n            visible: parent.held > 0.01\n            opacity: Math.min(1, parent.held * 1.6)\n            Rectangle {\n                anchors.fill: parent; radius: mangoGlass.r\n                color: control.dark ? Qt.rgba(1, 1, 1, 0.08) : Qt.rgba(1, 1, 1, 0.28)\n            }\n            Rectangle {\n                anchors.fill: parent; anchors.margins: -0.5\n                radius: mangoGlass.r + 0.5\n                color: "transparent"\n                border.width: 0.6\n                border.color: control.dark ? Qt.rgba(0, 0, 0, 0.6) : Qt.rgba(0, 0, 0, 0.18)\n            }\n            Shape {\n                anchors.fill: parent\n                preferredRendererType: Shape.CurveRenderer\n                ShapePath {\n                    strokeColor: "transparent"\n                    fillRule: ShapePath.OddEvenFill\n                    fillGradient: LinearGradient {\n                        x1: 0; y1: 0\n                        x2: mangoGlass.w * 0.55; y2: mangoGlass.h\n                        GradientStop { position: 0.0; color: control.dark ? Qt.rgba(0.62, 0.83, 0.96, 1) : Qt.rgba(1, 1, 1, 1) }\n                        GradientStop { position: 0.35; color: control.dark ? Qt.rgba(0.76, 0.84, 0.90, 0.9) : Qt.rgba(0.97, 0.98, 1, 0.95) }\n                        GradientStop { position: 1.0; color: control.dark ? Qt.rgba(0.62, 0.62, 0.64, 0.68) : Qt.rgba(0.82, 0.83, 0.86, 0.9) }\n                    }\n                    PathSvg { path: mangoGlass.capsule(0, 0, mangoGlass.w, mangoGlass.h) + " " + mangoGlass.capsule(1, 1, mangoGlass.w - 2, mangoGlass.h - 2) }\n                }\n            }\n            Shape {\n                anchors.fill: parent\n                preferredRendererType: Shape.CurveRenderer\n                opacity: control.dark ? 1 : 0.35\n                ShapePath {\n                    strokeColor: "transparent"\n                    fillRule: ShapePath.OddEvenFill\n                    fillGradient: LinearGradient {\n                        x1: 0; y1: 0; x2: 0; y2: mangoGlass.h * 0.5\n                        GradientStop { position: 0.0; color: Qt.rgba(0.62, 0.81, 0.94, 0.9) }\n                        GradientStop { position: 0.25; color: Qt.rgba(0.62, 0.81, 0.94, 0) }\n                    }\n                    PathSvg { path: mangoGlass.capsule(0, 0, mangoGlass.w, mangoGlass.h) + " " + mangoGlass.capsule(2.2, 2.2, mangoGlass.w - 4.4, mangoGlass.h - 4.4) }\n                }\n            }\n        }\n        Item {\n            objectName: "glassSliderThumb"\n            anchors.centerIn: parent\n            width: 33\n            height: 21\n            // MangoOS: the knob always shows, as in macOS 26.\n            opacity: 1 - Math.min(1, Math.max(0, parent.held))\n'),
    ('offline/plasmoids/org.kde.mac-tahoe-liquid-kde.controlcenter/contents/ui/GlassSlider.qml', 'Control Center slider glass (track)',
     '    readonly property int trackHeight: compact ? 4 : 6\n',
     '    // MangoOS: macOS 26\'s Control Center sliders run on a 7.5-point track.\n    readonly property real trackHeight: 7.5\n'),
    ('offline/plasmoids/org.kde.mac-tahoe-liquid-kde.controlcenter/contents/ui/GlassSlider.qml', 'Control Center slider fill (dark: white)',
     '    readonly property color fillColor: compact ? ink : dark ? "#0a84ff" : "#007af5"\n',
     '    // MangoOS: macOS 26 fills Control Center\'s sliders white in dark mode.\n    readonly property color fillColor: compact ? ink : dark ? "#ffffff" : "#007af5"\n'),
    ('offline/plasmoids/org.kde.mac-tahoe-liquid-kde.controlcenter/contents/ui/main.qml', 'Control Center closes at once',
     '            target: popup; property: "tileScale"; to: 1.08\n            duration: Math.round(Kirigami.Units.longDuration * 0.75)\n',
     '            // MangoOS: the tiles stay put; KWin fades the whole panel out.\n            target: popup; property: "tileScale"; to: 1\n            duration: 0\n'),
    # macOS draws its alerts (Shut Down / Restart / Log Out, "The window is
    # not responding") in the same glass as About This Mac: give MangoOS's
    # alerts the "about" material. The green-button menu (apps/tiling-menu)
    # takes it too, as the menu bar's menus do.
    ("offline/kwin-effects/acrylic-glass/src/effect.cpp", "alerts use About This Mac's glass",
     "    const auto component = GlassMaterials::classify(w->window()->resourceClass(), caption, w->isDock(),\n",
     "    if (w->window()->resourceClass() == QStringLiteral(\"ksmserver-logout-greeter\")\n"
     "        || w->window()->resourceClass() == QStringLiteral(\"org.mangoos.NotResponding\")\n"
     "        || w->window()->resourceClass() == QStringLiteral(\"mangoos-not-responding\")\n"
     "        || w->window()->resourceClass() == QStringLiteral(\"mangoos-tiling-menu\")) {\n"
     "        // MangoOS: the alerts, and the green-button menu (as the menu bar's menus).\n"
     "        const auto about = m_componentMaterials.constFind(QStringLiteral(\"about\"));\n"
     "        if (about != m_componentMaterials.cend()) return about.value();\n"
     "    }\n"
     "    const auto component = GlassMaterials::classify(w->window()->resourceClass(), caption, w->isDock(),\n"),

    # The menu bar's own menus (the mango menu, the app menus beside it and
    # their submenus) use About This Mac's glass: the wallpaper blurred to an
    # even wash, its colour kept rich. Tahoe's dark shell menu drained the
    # colour and brightened the backdrop, so they looked white and washed out.
    # Only menus opened from the menu bar panel: desktop menus, apps' menus and
    # every other glass keep Tahoe's materials.
    ("offline/kwin-effects/acrylic-glass/src/effect.cpp", "menu bar menus use About This Mac's glass",
     "    if (component == QStringLiteral(\"menus\") && (w->window()->resourceClass() == QStringLiteral(\"plasmashell\")\n"
     "        || w->window()->resourceClass() == QStringLiteral(\"org.kde.plasmashell\"))\n"
     "        && w->window()->palette().color(QPalette::Window).lightnessF() < 0.5) {\n",
     "    if (component == QStringLiteral(\"menus\") && (w->window()->resourceClass() == QStringLiteral(\"plasmashell\")\n"
     "        || w->window()->resourceClass() == QStringLiteral(\"org.kde.plasmashell\"))) {\n"
     "        // MangoOS: a menu opened from the menu bar (directly or as a submenu)\n"
     "        // uses About This Mac's glass instead of the washed-out shell menu.\n"
     "        EffectWindow *root = w;\n"
     "        for (int depth = 0; depth < 8 && root->transientFor(); ++depth) root = root->transientFor();\n"
     "        if (root != w && root->isDock()) {\n"
     "            const auto about = m_componentMaterials.constFind(QStringLiteral(\"about\"));\n"
     "            if (about != m_componentMaterials.cend()) return about.value();\n"
     "        }\n"
     "    }\n"
     "    if (component == QStringLiteral(\"menus\") && (w->window()->resourceClass() == QStringLiteral(\"plasmashell\")\n"
     "        || w->window()->resourceClass() == QStringLiteral(\"org.kde.plasmashell\"))\n"
     "        && w->window()->palette().color(QPalette::Window).lightnessF() < 0.5) {\n"),

    # About This Mac: macOS 26's glass, the wallpaper blurred to an even wash,
    # richer in colour (its red drained off the sky), behind the window's
    # near-black tint (AboutWindow.qml). The same in every glass preset.
    # Never 0 in Light mode: the effect reads 0 as "opaque" and draws no glass,
    # which left About This Mac and Pantry's desktop menus see-through in
    # Frosted (Tahoe's Frosted had 0; Water's 91 is used instead).
    ("offline/kwin-effects/acrylic-glass/src/presets.json", "About This Mac glass",
     "      \"about\": {\n        \"BlurStrength\": 2.61,\n        \"Brightness\": 0.95,\n        \"DarkGradientOverlay\": true,\n        \"GradientBottomColor\": \"#ffffff\",\n        \"GradientCenterColor\": \"#ffffff\",\n        \"GradientCenterPosition\": 0.3,\n        \"GradientTopColor\": \"#ffffff\",\n        \"GradientTopOpacity\": 0.46,\n        \"HighlightWidth\": 20,\n        \"MagnifyGlassStrength\": 0.2,\n        \"RefractionWidth\": 38.32,\n        \"RgbDriftStrength\": 6.79,\n        \"SurfaceTransparencyDark\": 99,\n        \"SurfaceTransparencyLight\": 91\n      }",
     "      \"about\": {\n        \"BlurStrength\": 15,\n        \"Brightness\": 0.95,\n        \"DarkGradientOverlay\": true,\n        \"GradientBottomColor\": \"#ffffff\",\n        \"GradientCenterColor\": \"#ffffff\",\n        \"GradientCenterPosition\": 0.3,\n        \"GradientTopColor\": \"#ffffff\",\n        \"GradientTopOpacity\": 0.46,\n        \"HighlightWidth\": 20,\n        \"MagnifyGlassStrength\": 0.2,\n        \"RefractionWidth\": 38.32,\n        \"Saturation\": 1.7,\n        \"RgbDriftStrength\": 6.79,\n        \"SurfaceTransparencyDark\": 97,\n        \"SurfaceTransparencyLight\": 91\n      }"),
    ("offline/kwin-effects/acrylic-glass/src/presets.json", "About This Mac glass",
     "      \"about\": {\n        \"BlurStrength\": 7.01,\n        \"Brightness\": 0.95,\n        \"GradientBottomColor\": \"#ffffff\",\n        \"GradientCenterColor\": \"#ffffff\",\n        \"GradientCenterOpacity\": 0,\n        \"GradientCenterPosition\": 0.3,\n        \"GradientTopColor\": \"#ffffff\",\n        \"GradientTopOpacity\": 0,\n        \"HighlightWidth\": 20,\n        \"MagnifyGlassStrength\": 0.2,\n        \"RefractionWidth\": 40,\n        \"RgbDriftStrength\": 1,\n        \"SurfaceTransparencyDark\": 99,\n        \"SurfaceTransparencyLight\": 10.63\n      }",
     "      \"about\": {\n        \"BlurStrength\": 15,\n        \"Brightness\": 0.95,\n        \"GradientBottomColor\": \"#ffffff\",\n        \"GradientCenterColor\": \"#ffffff\",\n        \"GradientCenterOpacity\": 0,\n        \"GradientCenterPosition\": 0.3,\n        \"GradientTopColor\": \"#ffffff\",\n        \"GradientTopOpacity\": 0,\n        \"HighlightWidth\": 20,\n        \"MagnifyGlassStrength\": 0.2,\n        \"RefractionWidth\": 40,\n        \"Saturation\": 1.7,\n        \"RgbDriftStrength\": 1,\n        \"SurfaceTransparencyDark\": 97,\n        \"SurfaceTransparencyLight\": 10.63\n      }"),
    ("offline/kwin-effects/acrylic-glass/src/presets.json", "About This Mac glass",
     "      \"about\": {\n        \"BlurStrength\": 15.65,\n        \"Brightness\": 0.95,\n        \"GradientBottomColor\": \"#ffffff\",\n        \"GradientCenterColor\": \"#ffffff\",\n        \"GradientCenterPosition\": 0.3,\n        \"GradientTopColor\": \"#ffffff\",\n        \"HighlightWidth\": 20,\n        \"MagnifyGlassStrength\": 0.024,\n        \"RefractionWidth\": 45,\n        \"RgbDriftStrength\": 7.5,\n        \"SurfaceTransparencyDark\": 81.56,\n        \"SurfaceTransparencyLight\": 0\n      }",
     "      \"about\": {\n        \"BlurStrength\": 15,\n        \"Brightness\": 0.95,\n        \"GradientBottomColor\": \"#ffffff\",\n        \"GradientCenterColor\": \"#ffffff\",\n        \"GradientCenterPosition\": 0.3,\n        \"GradientTopColor\": \"#ffffff\",\n        \"HighlightWidth\": 20,\n        \"MagnifyGlassStrength\": 0.024,\n        \"RefractionWidth\": 45,\n        \"Saturation\": 1.7,\n        \"RgbDriftStrength\": 7.5,\n        \"SurfaceTransparencyDark\": 97,\n        \"SurfaceTransparencyLight\": 91\n      }"),
    # A fully transparent window gets no glass: the glass fades with the
    # effects' own opacity (data.opacity()) only, so a window made invisible
    # with its window opacity (the HUD while Control Center is open: the
    # mangoos_quiethud KWin script) still showed a pane of glass.
    ("offline/kwin-effects/acrylic-glass/src/effect.cpp", "no glass for a transparent window",
     '    if (!shouldBlur(w, mask, data)) {\n        return;\n    }\n\n    if (data.opacity() == 1.0 && opaqueClientCoversFrame(w, mask)) {',
     '    if (!shouldBlur(w, mask, data)) {\n        return;\n    }\n\n'
     '    if (w->opacity() <= 0.0) { // MangoOS: a fully transparent window has no glass\n        return;\n    }\n\n'
     '    if (data.opacity() == 1.0 && opaqueClientCoversFrame(w, mask)) {'),
    # The volume and brightness HUD (desktop/osd/Osd.qml: plasmashell's
    # on-screen display, a layer-shell surface, so it has no caption) gets
    # its own glass: macOS 26's HUD is clear, deeply tinted glass with a
    # coloured rim, not the frosted "general" material every unknown window
    # falls into. It starts from the Control Center's glass; kwinrc
    # [Effect-liquidglass] ComponentMaterials {"hud": {...}} can adjust it.
    ("offline/kwin-effects/acrylic-glass/src/effect.cpp", "HUD glass (classify)",
     '    const auto component = GlassMaterials::classify(w->window()->resourceClass(), caption, w->isDock(),\n',
     '    if (w->isOnScreenDisplay() && (w->window()->resourceClass() == QStringLiteral("plasmashell")\n'
     '        || w->window()->resourceClass() == QStringLiteral("org.kde.plasmashell"))) {\n'
     '        // MangoOS: the volume/brightness HUD.\n'
     '        const auto hud = m_componentMaterials.constFind(QStringLiteral("hud"));\n'
     '        if (hud != m_componentMaterials.cend()) return hud.value();\n'
     '    }\n'
     '    const auto component = GlassMaterials::classify(w->window()->resourceClass(), caption, w->isDock(),\n'),
    # ...with a smooth rounded edge: KWin only fits the rounded shape to
    # docks, menus, popups and notifications, and cut the HUD's glass to its
    # region in whole-point steps.
    ("offline/kwin-effects/acrylic-glass/src/effect.cpp", "HUD glass (smooth edge)",
     '                || w->isPopupMenu() || (w->isAppletPopup() || w->isNotification() || w->isCriticalNotification()) || w->isPopupWindow())) {\n',
     '                || w->isPopupMenu() || w->isOnScreenDisplay() /* MangoOS: HUD */\n'
     '                || (w->isAppletPopup() || w->isNotification() || w->isCriticalNotification()) || w->isPopupWindow())) {\n'),
    ("offline/kwin-effects/acrylic-glass/src/effect.cpp", "HUD glass (material)",
     '    components.insert(QStringLiteral("other_status_panels"), otherPanels);\n',
     '    components.insert(QStringLiteral("other_status_panels"), otherPanels);\n'
     '    // MangoOS: the volume/brightness HUD\'s glass, measured against macOS 26.\n'
     '    components.insert(QStringLiteral("hud"), GlassMaterials::merge(GlassMaterials::merge(\n'
     '        components.value(QStringLiteral("control-center")).toObject(),\n'
     '        // Fitted to both reference videos (dark purple and light teal\n'
     '        // wallpapers): the backdrop pulled toward a dark mid tone, its\n'
     '        // colour much richer; clear, with a brighter rim of its own colour.\n'
     '        QJsonDocument::fromJson(R"({"Brightness": 0.87, "Contrast": 0.65, "Saturation": 2.5,\n'
     '            "HighlightStrength": 1.0, "HighlightWidth": 3.2, "EdgeLensDepth": 0, "RefractionWidth": 0,\n'
     '            "MagnifyGlassStrength": 0, "RgbDriftStrength": 0, "BackdropFeather": 0, "BackdropGap": 0,\n'
     '            "BackdropShadow": 0, "BackdropTopFade": 0})").object()),\n'
     '        QJsonDocument::fromJson(group.readEntry("ComponentMaterials", QString()).toUtf8()).object()\n'
     '            .value(QStringLiteral("hud")).toObject()));\n'),
    # No glass behind a window while MangoOS Genie bends it to or from the
    # Dock: windows that force their glass (Pantry, Settings) skipped the
    # "transformed window" check, leaving a window-sized block of glass
    # behind the animation. Genie flags the window while it animates.
    ('offline/kwin-effects/acrylic-glass/src/effect.cpp', 'no glass during Genie',
     '    if ((scaled || translated) && !w->data(WindowForceBlurRole).toBool()) {\n',
     '    if (w->data(0x4d47454e).toBool()) { // MangoOS Genie is animating this window\n        return false;\n    }\n    if ((scaled || translated) && !w->data(WindowForceBlurRole).toBool()) {\n'),
    # Light mode: macOS 26's Launchpad and Spotlight are bright frosted glass
    # with dark text. Tahoe draws them as dark glass in both modes (KWin
    # rolls bright backdrops down under white text). Keep that for Dark mode
    # only, and give Light mode white glass, dark ink and light pills.
    ('offline/kwin-effects/acrylic-glass/src/effect.cpp', 'light Launchpad and Spotlight glass (KWin)',
     '    const float surfaceOpacity = material.launcherTint ? opacity : opacity * opacity;\n',
     '    // MangoOS: Launchpad and Spotlight roll bright backdrops down for white\n    // text in Dark mode only; Light mode is bright glass with dark text.\n    const bool launcherTint = material.launcherTint && windowPalette.color(QPalette::Window).lightnessF() < 0.5;\n    const float surfaceOpacity = launcherTint ? opacity : opacity * opacity;\n'),
    ('offline/kwin-effects/acrylic-glass/src/effect.cpp', 'light Launchpad and Spotlight glass (KWin)',
     '        pass.shader->setUniform(pass.launcherTintLocation, int(material.launcherTint));\n',
     '        pass.shader->setUniform(pass.launcherTintLocation, int(launcherTint));\n'),
    # The HUD's rim (see "HUD glass" above): the glass's own colour made
    # brighter along the edge, where the other materials add a white sheen.
    ('offline/kwin-effects/acrylic-glass/src/shaders/highlight.glsl', 'HUD glass (tinted rim, shader)', '    return mix(color, vec3(0.87, 0.93, 1.0), clamp(intensity, 0.0, 0.95));\n}\n', "    return mix(color, vec3(0.87, 0.93, 1.0), clamp(intensity, 0.0, 0.95));\n}\n\n// MangoOS: macOS 26's HUD rim is the glass itself, brighter (no white\n// sheen), in the same band as the highlight.\nvec3 lgApplyTintedRim(vec3 color, float inside, vec2 outNorm, float highlightWidth, float highlightStrength)\n{\n    float band = max(highlightWidth, 1.0);\n    float rim = exp(-inside * (3.0 / band)) * smoothstep(0.0, 2.0, inside);\n    float k = rim * highlightStrength * lgRimAngularWeight(outNorm);\n    // Overlaid on macOS 26: the rim brightens the glass's own colour\n    // (about 1.3x) with a little neutral light, and adds no saturation.\n    return max(color * (1.0 + k) + vec3(0.03) * k, 0.0);\n}\n"),
    ('offline/kwin-effects/acrylic-glass/src/shaders/glass.glsl', 'HUD glass (tinted rim, uniform)', 'uniform bool launcherTint;\n', 'uniform bool launcherTint;\nuniform bool tintedRim;\n'),
    ('offline/kwin-effects/acrylic-glass/src/shaders/glass.glsl', 'HUD glass (tinted rim, rim)', '    if (highlightStrength > 0.0) {\n        col = lgApplyHighlight(col, inside, outNorm, highlightWidth, highlightStrength, dockSurface);\n    }\n', "    if (highlightStrength > 0.0) {\n        col = tintedRim // MangoOS: the HUD's rim\n            ? lgApplyTintedRim(col, inside, outNorm, highlightWidth, highlightStrength)\n            : lgApplyHighlight(col, inside, outNorm, highlightWidth, highlightStrength, dockSurface);\n    }\n"),
    ('offline/kwin-effects/acrylic-glass/src/shaders/glass_core.glsl', 'HUD glass (tinted rim, core uniform)', 'uniform bool launcherTint;\n', 'uniform bool launcherTint;\nuniform bool tintedRim;\n'),
    ('offline/kwin-effects/acrylic-glass/src/shaders/glass_core.glsl', 'HUD glass (tinted rim, core rim)', '    if (highlightStrength > 0.0) {\n        col = lgApplyHighlight(col, inside, outNorm, highlightWidth, highlightStrength, dockSurface);\n    }\n', "    if (highlightStrength > 0.0) {\n        col = tintedRim // MangoOS: the HUD's rim\n            ? lgApplyTintedRim(col, inside, outNorm, highlightWidth, highlightStrength)\n            : lgApplyHighlight(col, inside, outNorm, highlightWidth, highlightStrength, dockSurface);\n    }\n"),
    ('offline/kwin-effects/acrylic-glass/src/effect.h', 'HUD glass (tinted rim, location)', '        int launcherTintLocation;\n', '        int launcherTintLocation;\n        int tintedRimLocation; // MangoOS\n'),
    ('offline/kwin-effects/acrylic-glass/src/effect.h', 'HUD glass (tinted rim, material)', '        bool launcherTint = false;\n', '        bool launcherTint = false;\n        bool tintedRim = false; // MangoOS: the HUD\n'),
    ('offline/kwin-effects/acrylic-glass/src/effect.cpp', 'HUD glass (tinted rim, look up)', '        m_roundedOnscreenPass.launcherTintLocation = m_roundedOnscreenPass.shader->uniformLocation("launcherTint");\n', '        m_roundedOnscreenPass.launcherTintLocation = m_roundedOnscreenPass.shader->uniformLocation("launcherTint");\n        m_roundedOnscreenPass.tintedRimLocation = m_roundedOnscreenPass.shader->uniformLocation("tintedRim");\n'),
    ('offline/kwin-effects/acrylic-glass/src/effect.cpp', 'HUD glass (tinted rim, set)', '        material.launcherTint = it.key() == QStringLiteral("apps") || it.key() == QStringLiteral("search");\n', '        material.launcherTint = it.key() == QStringLiteral("apps") || it.key() == QStringLiteral("search");\n        material.tintedRim = it.key() == QStringLiteral("hud");\n'),
    # The HUD's glass fades in and out with the HUD (mangoos_hud), as on
    # macOS; other glass fades as the square of the window's opacity.
    ('offline/kwin-effects/acrylic-glass/src/effect.cpp', 'HUD glass (fades with the HUD)', '    const float surfaceOpacity = launcherTint ? opacity : opacity * opacity;\n', '    const float surfaceOpacity = launcherTint || material.tintedRim /* MangoOS: the HUD */ ? opacity : opacity * opacity;\n'),
    ('offline/kwin-effects/acrylic-glass/src/effect.cpp', 'HUD glass (tinted rim, draw)', '        pass.shader->setUniform(pass.launcherTintLocation, int(launcherTint));\n', '        pass.shader->setUniform(pass.launcherTintLocation, int(launcherTint));\n            pass.shader->setUniform(pass.tintedRimLocation, int(material.tintedRim));\n'),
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
    # ---- MangoOS Spotlight as macOS 26 (from recordings) ----
    # macOS 26 (dark): the search bar is one even smoky glass, not darker at the top.
    ('offline/plasmoids/org.kde.mac-tahoe-liquid-kde.launcher/contents/ui/SpotlightWindow.qml', 'Spotlight: even glass bar',
     '            surfaceGradient: popup.siriSurface ? siriInputGlass : popup.modeButtons && popup.dark ? inputGlass : null\n',
     '            surfaceGradient: popup.siriSurface ? siriInputGlass : null   // MangoOS: even glass, as macOS 26\n'
     '            painted: !popup.liquid\n'),
    # A pane can leave its painting to the liquid shape (below) while keeping its glass.
    ('offline/plasmoids/org.kde.mac-tahoe-liquid-kde.launcher/contents/ui/SpotlightWindow.qml', 'Spotlight: panes can hand their paint over',
     '            property Gradient surfaceGradient: null\n',
     '            property Gradient surfaceGradient: null\n'
     '            property bool painted: true   // MangoOS\n'),
    ('offline/plasmoids/org.kde.mac-tahoe-liquid-kde.launcher/contents/ui/SpotlightWindow.qml', 'Spotlight: panes can hand their paint over (loader)',
     '                sourceComponent: pane.circularCorners ? roundedGlass : shapedGlass\n',
     '                sourceComponent: pane.circularCorners ? roundedGlass : shapedGlass\n'
     '                visible: pane.painted\n'),

    # Opening, as on macOS 26 (measured frame by frame from a recording, 30 fps):
    # the bar fades in at full width from a little larger (0.1 s) and rests
    # (0.3 s). Then (0.37 s) its end pulls back, a thin drip pushes out of it and
    # swells into one lumpy blob, which pinches off the bar and beads into the
    # four circles, joined by thinning bridges until they snap apart. The bar
    # and the circles are drawn as one shape meanwhile (shaders/spotlightliquid.frag).
    # Typing runs the same thing backwards: the circles flow into the bar.
    ('offline/plasmoids/org.kde.mac-tahoe-liquid-kde.launcher/contents/ui/SpotlightWindow.qml', 'Spotlight: liquid opening (state)',
     '    readonly property real chooserProgress: smartSearch ? 0 : Math.max(0, trailingControls)\n',
     '    readonly property real chooserProgress: smartSearch ? 0 : Math.max(0, trailingControls)\n'
     '    // MangoOS: the liquid opening of macOS 26 (see shaders/spotlightliquid.frag).\n'
     '    property real intro: 1\n'
     '    property real split: 1\n'
     '    // A value along keyframes [[step, value], ...], straight between them.\n'
     '    function track(keys, t) {\n'
     '        if (t <= keys[0][0]) return keys[0][1];\n'
     '        for (let i = 1; i < keys.length; ++i) {\n'
     '            const a = keys[i - 1], b = keys[i];\n'
     '            if (t <= b[0]) return a[1] + (b[1] - a[1]) * (t - a[0]) / (b[0] - a[0]);\n'
     '        }\n'
     '        return keys[keys.length - 1][1];\n'
     '    }\n'
     '    readonly property int fullButtonSize: Math.max(0, Math.min(barHeight, Math.floor((surfaceWidth - 96) / modes.length) - 8))\n'
     '    readonly property real liquidStep: split < 1 ? split : chooserProgress\n'
     '    readonly property bool liquid: !smartSearch && !previewing && modes.length === 4 && fullButtonSize > 0\n'
     '        && liquidStep < 1 && (split < 1 || liquidStep > 0)\n'
     '    // Where the bar ends once the circles are out, and the room they take.\n'
     '    readonly property real liquidSpan: modes.length * (fullButtonSize + 8)\n'
     '    readonly property real liquidBar: canvas.width - liquidSpan\n'
     '    readonly property real liquidBarRight: liquidBar + liquidSpan * track([[0, 1], [0.021, 0.967], [0.064, 0.73], [0.106, 0.428], [0.149, 0.3], [0.191, 0.15], [0.234, 0.02], [0.261, -0.082], [0.304, -0.085], [0.348, -0.071], [0.391, -0.049], [0.435, -0.025], [0.478, -0.009], [0.522, 0.002], [0.565, 0.005], [0.609, 0.006], [0.652, 0.005], [0.696, 0.005], [0.739, 0.002], [0.783, 0]], liquidStep)\n'
     '    readonly property real liquidRadius: fullButtonSize / 2 * track([[0, 0.35], [0.174, 0.42], [0.217, 0.6], [0.26, 0.85], [0.304, 0.95], [0.348, 1]], liquidStep)\n'
     '    readonly property real liquidLeft: liquidBar + track([[0, -0.4 * liquidSpan], [0.13, -0.25 * liquidSpan], [0.174, -0.18 * liquidSpan], [0.217, -0.1 * liquidSpan], [0.261, 8]], liquidStep)\n'
     '    readonly property real liquidRight: liquidBar + liquidSpan * track([[0, 0], [0.13, 0.39], [0.174, 0.583], [0.217, 0.727], [0.261, 0.832], [0.304, 0.919], [0.348, 0.964], [0.391, 1.005], [0.435, 1.03], [0.478, 1.041], [0.522, 1.042], [0.565, 1.041], [0.609, 1.036], [0.652, 1.028], [0.696, 1.022], [0.739, 1.016], [0.783, 1.011], [0.826, 1.006], [0.87, 1.003], [0.913, 1.002], [0.957, 1]], liquidStep)\n'
     '    // Once a circle pinches off it springs past its place and back, and comes\n'
     '    // off stretched wide and rounds up: each a beat after the one before\n'
     '    // (measured on macOS 26, frame by frame; offsets in circle pitches).\n'
     '    readonly property var liquidOffsets: [\n'
     '        track([[0.304, 0], [0.348, 0.056], [0.391, 0.019], [0.435, 0], [0.478, -0.003], [0.522, 0]], liquidStep),\n'
     '        track([[0.348, 0], [0.391, 0.139], [0.435, 0.046], [0.478, 0], [0.522, -0.027], [0.565, -0.044], [0.609, -0.053], [0.652, -0.049], [0.696, -0.041], [0.739, -0.029], [0.783, -0.023], [0.826, -0.014], [0.913, -0.001], [1, 0]], liquidStep),\n'
     '        track([[0.435, 0], [0.478, 0.053], [0.522, 0.018], [0.565, 0.003], [0.609, -0.016], [0.652, -0.023], [0.696, -0.028], [0.739, -0.03], [0.783, -0.027], [0.826, -0.021], [0.87, -0.019], [0.913, -0.012], [0.957, -0.007], [1, 0]], liquidStep),\n'
     '        track([[0.478, 0], [0.522, -0.003], [0.565, -0.006], [0.609, -0.009], [0.739, -0.009], [0.783, -0.006], [0.826, -0.003], [0.913, -0.003], [0.957, 0]], liquidStep)\n'
     '    ]\n'
     '    readonly property var liquidStretch: [\n'
     '        track([[0.304, 1], [0.348, 1.135], [0.391, 1.06], [0.435, 1.03], [0.478, 1.008], [0.522, 1]], liquidStep),\n'
     '        track([[0.348, 1], [0.391, 1.158], [0.435, 1.06], [0.478, 1.045], [0.522, 1.045], [0.565, 1.03], [0.609, 1.023], [0.652, 1.008], [0.696, 1.008], [0.739, 1]], liquidStep),\n'
     '        track([[0.435, 1], [0.478, 1.038], [0.609, 1.038], [0.652, 1.03], [0.696, 1.023], [0.739, 1.008], [0.783, 1.015], [0.826, 1]], liquidStep),\n'
     '        track([[0.478, 1], [0.522, 1.008], [0.565, 1.015], [0.609, 1.023], [0.739, 1.023], [0.783, 1.015], [0.826, 1.008], [0.913, 1.008], [0.957, 1]], liquidStep)\n'
     '    ]\n'
     '    readonly property var liquidCenters: {\n'
     '        const r = liquidRadius, step = Math.max(0, liquidRight - liquidLeft - 2 * r) / 3;\n'
     '        return [0, 1, 2, 3].map(i => liquidLeft + r + i * step + liquidOffsets[i] * liquidSpan / 4);\n'
     '    }\n'
     '    readonly property real liquidBlend: fullButtonSize / 2 * track([[0, 1.2], [0.26, 1], [0.304, 0.8], [0.348, 0.6], [0.391, 0.4], [0.435, 0.25], [0.478, 0.12], [0.522, 0]], liquidStep)\n'
     '    readonly property real liquidBarBlend: fullButtonSize / 2 * track([[0, 1.2], [0.217, 1], [0.26, 0.5], [0.29, 0]], liquidStep)\n'
     '    // The circles pinch off one at a time, left to right (macOS 26: the first\n'
     '    // lets go 3 frames before the second, the last 1 frame after that).\n'
     '    readonly property var liquidGaps: [\n'
     '        fullButtonSize / 2 * track([[0, 1.2], [0.26, 1], [0.304, 0.8], [0.33, 0.35], [0.348, 0]], liquidStep),\n'
     '        fullButtonSize / 2 * track([[0, 1.2], [0.26, 1], [0.304, 0.8], [0.348, 0.45], [0.391, 0]], liquidStep),\n'
     '        fullButtonSize / 2 * track([[0, 1.2], [0.26, 1], [0.304, 0.8], [0.348, 0.6], [0.391, 0.45], [0.435, 0.25], [0.478, 0]], liquidStep)\n'
     '    ]\n'
     '    readonly property real liquidTail: fullButtonSize / 2 * track([[0, 0.3], [0.13, 0.3], [0.174, 0.45], [0.217, 0.7], [0.26, 0.6], [0.304, 0.4], [0.348, 0.25], [0.391, 0]], liquidStep)\n'
     '    // The glass behind the liquid shape: its bridges as capsules (each as thick\n'
     '    // as the melted shape at its middle), besides the bar and the circles.\n'
     '    readonly property var liquidBridges: {\n'
     '        if (!liquid) return [];\n'
     '        const out = [], c = liquidCenters, r = liquidRadius, k = liquidBlend, mid = barHeight / 2;\n'
     '        const bridge = (x0, x1, half) => {\n'
     '            if (half > 0.5 && x1 > x0) out.push({x: x0, y: mid - half, width: x1 - x0, height: 2 * half, radius: half});\n'
     '        };\n'
     '        const neck = (ra, d, blend) => Math.min(ra, Math.sqrt(Math.max(0, Math.pow(ra + blend / 4, 2) - d * d / 4)));\n'
     '        bridge(c[0], c[3], liquidTail);\n'
     '        for (let i = 0; i < 3; ++i) bridge(c[i], c[i + 1], neck(r, c[i + 1] - c[i], liquidGaps[i]));\n'
     '        const end = liquidBarRight - mid;\n'
     '        bridge(end, c[0], neck(Math.min(mid, r), c[0] - end, liquidBarBlend));\n'
     '        return out;\n'
     '    }\n'
     '    readonly property real liquidIcons: liquid ? track([[0.348, 0], [0.478, 1]], liquidStep) : 1\n'
     '    readonly property SequentialAnimation openAnimation: SequentialAnimation {\n'
     '        NumberAnimation { target: popup; property: "intro"; from: 0; to: 1; duration: 100; easing.type: Easing.OutCubic }\n'
     '        PauseAnimation { duration: 230 }\n'
     '        NumberAnimation { target: popup; property: "split"; from: 0; to: 1; duration: 770 }\n'
     '    }\n'),
    ('offline/plasmoids/org.kde.mac-tahoe-liquid-kde.launcher/contents/ui/SpotlightWindow.qml', 'Spotlight: liquid opening (start)',
     '        input.clear();\n        choosing = false;\n        position();\n        visible = true;\n',
     '        input.clear();\n        choosing = false;\n        position();\n'
     '        // MangoOS: the liquid opening (not for Siri, nor with animations off).\n'
     '        const animate = !smart && kicker.switchDuration > 0 && !visible;\n'
     '        intro = animate ? 0 : 1;\n'
     '        split = animate ? 0 : 1;\n'
     '        visible = true;\n'
     '        if (animate) openAnimation.restart();\n'),
    ('offline/plasmoids/org.kde.mac-tahoe-liquid-kde.launcher/contents/ui/SpotlightWindow.qml', 'Spotlight: liquid opening (glass)',
     '        surfaces: {\n            const regions = popup.previewing ? [previewPane.glassRegion] : field.visible ? [field.glassRegion] : [];\n',
     '        surfaces: {\n            if (popup.intro < 0.4) return [];   // MangoOS: the glass appears with the bar\n'
     '            const regions = popup.previewing ? [previewPane.glassRegion] : field.visible ? [field.glassRegion] : [];\n'
     '            if (popup.liquid) for (const bridge of popup.liquidBridges) regions.push(bridge);\n'),
    ('offline/plasmoids/org.kde.mac-tahoe-liquid-kde.launcher/contents/ui/SpotlightWindow.qml', 'Spotlight: liquid opening (fade in)',
     '        scale: popup.uiScale\n        transformOrigin: Item.TopLeft\n        id: canvas\n',
     '        scale: popup.uiScale\n        transformOrigin: Item.TopLeft\n        id: canvas\n'
     '        // MangoOS: the bar fades in stretched wide and squashed flat, and springs into shape.\n'
     '        opacity: popup.intro\n'
     '        transform: Scale {\n'
     '            origin.x: canvas.width / 2; origin.y: popup.barHeight / 2\n'
     '            xScale: 1 + 0.09 * (1 - popup.intro); yScale: 1 - 0.2 * (1 - popup.intro)\n'
     '        }\n'),
    ('offline/plasmoids/org.kde.mac-tahoe-liquid-kde.launcher/contents/ui/SpotlightWindow.qml', 'Spotlight: liquid opening (field)',
     '                : canvas.width - buttons.count * (popup.modeButtonSize + popup.modeButtonGap)\n',
     '                : popup.liquid ? popup.liquidBarRight : canvas.width - buttons.count * (popup.modeButtonSize + popup.modeButtonGap)\n'),
    ('offline/plasmoids/org.kde.mac-tahoe-liquid-kde.launcher/contents/ui/SpotlightWindow.qml', 'Spotlight: liquid opening (circles)',
     '                x: field.width + popup.modeButtonGap + index * (width + popup.modeButtonGap)\n'
     '                y: Math.round((popup.barHeight - height) / 2)\n'
     '                width: popup.modeButtonSize; height: width\n',
     '                x: popup.liquid ? popup.liquidCenters[index] - popup.liquidRadius * popup.liquidStretch[index] : field.width + popup.modeButtonGap + index * (width + popup.modeButtonGap)\n'
     '                y: (popup.barHeight - height) / 2\n'
     '                width: popup.liquid ? 2 * popup.liquidRadius * popup.liquidStretch[index] : popup.modeButtonSize; height: popup.liquid ? 2 * popup.liquidRadius : width\n'
     '                painted: !popup.liquid\n'),
    ('offline/plasmoids/org.kde.mac-tahoe-liquid-kde.launcher/contents/ui/SpotlightWindow.qml', 'Spotlight: liquid opening (icons)',
     '                    scale: Math.min(popup.chooserProgress, button.width / width)\n',
     '                    scale: Math.min(popup.chooserProgress, button.width / width)\n'
     '                    opacity: popup.liquidIcons\n'),
    ('offline/plasmoids/org.kde.mac-tahoe-liquid-kde.launcher/contents/ui/SpotlightWindow.qml', 'Spotlight: liquid opening (shape)',
     '        GlassPane {\n            id: body\n',
     '        // MangoOS: while Spotlight opens, and while the circles flow back in as\n'
     '        // you type, the bar and the circles are one liquid shape.\n'
     '        ShaderEffect {\n'
     '            visible: popup.liquid\n'
     '            width: canvas.width; height: popup.barHeight\n'
     '            readonly property size size: Qt.size(width, height)\n'
     '            readonly property real barRight: popup.liquidBarRight\n'
     '            readonly property real barHeight: popup.barHeight\n'
     '            readonly property vector4d centers: Qt.vector4d(popup.liquidCenters[0], popup.liquidCenters[1], popup.liquidCenters[2], popup.liquidCenters[3])\n'
     '            readonly property real radius: popup.liquidRadius\n'
     '            readonly property vector4d stretch: Qt.vector4d(popup.liquidStretch[0], popup.liquidStretch[1], popup.liquidStretch[2], popup.liquidStretch[3])\n'
     '            readonly property real blend: popup.liquidBlend\n'
     '            readonly property vector4d gaps: Qt.vector4d(popup.liquidGaps[0], popup.liquidGaps[1], popup.liquidGaps[2], 0)\n'
     '            readonly property real barBlend: popup.liquidBarBlend\n'
     '            readonly property real tail: popup.liquidTail\n'
     '            readonly property real rimWidth: field.rimWidth\n'
     '            readonly property real pixel: 1 / Math.max(0.1, popup.uiScale * Screen.devicePixelRatio)\n'
     '            readonly property vector4d fill: Qt.vector4d(field.fill.r, field.fill.g, field.fill.b, field.fill.a)\n'
     '            readonly property vector4d rim: Qt.vector4d(popup.rimIdle.r, popup.rimIdle.g, popup.rimIdle.b, popup.rimIdle.a)\n'
     '            fragmentShader: Qt.resolvedUrl("shaders/spotlightliquid.frag.qsb")\n'
     '        }\n'
     '        GlassPane {\n            id: body\n'),

    # Typing: macOS shows the top hit's name beside the text ("wolf - LibreWolf")
    # and its icon at the end of the bar.
    ('offline/plasmoids/org.kde.mac-tahoe-liquid-kde.launcher/contents/ui/SpotlightWindow.qml', 'Spotlight: top hit in the bar',
     '            ControlsImpl.IconImage {\n'
     '                visible: (!popup.browsing || !kicker.appsWindow.clipboardMode) && popup.smartSearch',
     '            // MangoOS: the top hit beside the text and its icon at the end, as macOS 26.\n'
     '            readonly property bool showTopHit: !popup.smartSearch && !popup.browsing && !popup.previewing\n'
     '                && input.text.trim().length > 0 && popup.topName.length > 0 && list.count > 0\n'
     '            Rectangle {\n'
     '                visible: inputRow.showTopHit && hitLabel.text.length > 0\n'
     '                x: input.leftPadding + input.contentWidth + 8\n'
     '                anchors.verticalCenter: parent.verticalCenter\n'
     '                width: Math.min(hitLabel.implicitWidth + 16, Math.max(0, parent.width - x - 64)); height: 30\n'
     '                radius: 8\n'
     '                color: popup.dark ? Qt.rgba(1, 1, 1, 0.1) : Qt.rgba(0, 0, 0, 0.05)\n'
     '                SearchLabel {\n'
     '                    id: hitLabel\n'
     '                    anchors.fill: parent; leftPadding: 8; rightPadding: 8\n'
     '                    verticalAlignment: Text.AlignVCenter; elide: Text.ElideRight\n'
     '                    text: popup.quickAction.length ? "\\u2014 " + popup.quickAction : "\\u2014 " + popup.topName\n'
     '                    color: popup.ink; opacity: 0.55; font.pixelSize: 18\n'
     '                }\n'
     '            }\n'
     '            LauncherIcon {\n'
     '                visible: inputRow.showTopHit && popup.topIcon.length > 0\n'
     '                anchors.right: parent.right; anchors.rightMargin: 14\n'
     '                anchors.verticalCenter: parent.verticalCenter\n'
     '                width: 32; height: 32\n'
     '                source: popup.topIcon\n'
     '                applicationIcon: popup.topIsApp\n'
     '            }\n'
     '            ControlsImpl.IconImage {\n'
     '                visible: (!popup.browsing || !kicker.appsWindow.clipboardMode) && popup.smartSearch'),
    ('offline/plasmoids/org.kde.mac-tahoe-liquid-kde.launcher/contents/ui/SpotlightWindow.qml', 'Spotlight: top hit in the bar (room)',
     '                rightPadding: popup.conversation ? 86 : popup.smartSearch ? 114 : popup.browsing ? 54 : 16\n',
     '                rightPadding: popup.conversation ? 86 : popup.smartSearch ? 114 : popup.browsing ? 54 : inputRow.showTopHit ? 60 : 16\n'),
    ('offline/plasmoids/org.kde.mac-tahoe-liquid-kde.launcher/contents/ui/SpotlightWindow.qml', 'Spotlight: top hit (state)',
     '    readonly property var modeIconSizes: [34, 26, 28, 25]\n',
     '    readonly property var modeIconSizes: [34, 26, 28, 25]\n'
     '    // MangoOS: the first result, shown in the bar as on macOS 26.\n'
     '    property string topName: ""\n'
     '    property string topIcon: ""\n'
     '    property bool topIsApp: false\n'),

    # macOS 26's result rows: taller, with larger icons and a readable second line.
    ('offline/plasmoids/org.kde.mac-tahoe-liquid-kde.launcher/contents/ui/SpotlightWindow.qml', 'Spotlight: macOS result rows',
     '                height: classicCalculation ? (index === 0 ? 64 : 56) : 42\n',
     '                height: classicCalculation ? (index === 0 ? 64 : 56) : popup.smartSearch ? 42 : 52\n'
     '                // MangoOS: the first row feeds the top hit shown in the bar.\n'
     '                Binding { when: row.index === 0; target: popup; property: "topName"; value: row.model.display; restoreMode: Binding.RestoreNone }\n'
     '                Binding { when: row.index === 0; target: popup; property: "topIcon"; value: row.decoration; restoreMode: Binding.RestoreNone }\n'
     '                Binding { when: row.index === 0; target: popup; property: "topIsApp"; value: popup.actionResults || !!row.model.applicationIcon; restoreMode: Binding.RestoreNone }\n'),
    ('offline/plasmoids/org.kde.mac-tahoe-liquid-kde.launcher/contents/ui/SpotlightWindow.qml', 'Spotlight: macOS result rows (icon)',
     '                    LauncherIcon {\n'
     '                        width: 26\n'
     '                        height: parent.height\n'
     '                        source: row.decoration\n',
     '                    LauncherIcon {\n'
     '                        width: popup.smartSearch ? 26 : 34\n'
     '                        height: parent.height\n'
     '                        source: row.decoration\n'),
    ('offline/plasmoids/org.kde.mac-tahoe-liquid-kde.launcher/contents/ui/SpotlightWindow.qml', 'Spotlight: macOS result rows (text)',
     '                    Column {\n'
     '                        width: parent.width - 48\n'
     '                        anchors.verticalCenter: parent.verticalCenter\n'
     '                        SearchLabel { text: row.model.display; width: parent.width; color: popup.ink; elide: Text.ElideRight; font.pixelSize: 15 }\n'
     '                        SearchLabel { text: row.description || row.group; width: parent.width; color: popup.ink; opacity: .65; elide: Text.ElideMiddle; font.pixelSize: 11 }\n'
     '                    }\n',
     '                    Column {\n'
     '                        width: parent.width - 48 - (quickKeys.visible ? quickKeys.width + 12 : 0)\n'
     '                        anchors.verticalCenter: parent.verticalCenter\n'
     '                        SearchLabel { text: row.model.display; width: parent.width; color: popup.ink; elide: Text.ElideRight; font.pixelSize: popup.smartSearch ? 15 : 16 }\n'
     '                        SearchLabel { text: row.description || row.group; width: parent.width; color: popup.ink; opacity: .55; elide: Text.ElideMiddle; font.pixelSize: popup.smartSearch ? 11 : 13 }\n'
     '                    }\n'),

    # Quick keys (macOS 26): give an action a few letters; typing them in
    # Spotlight offers that action first.
    ('offline/plasmoids/org.kde.mac-tahoe-liquid-kde.launcher/contents/ui/SpotlightWindow.qml', 'Spotlight: quick keys (store)',
     '    property bool showAllMatches: false\n',
     '    property bool showAllMatches: false\n'
     '    // MangoOS: quick keys for actions (macOS 26), "tm" -> Start Timer.\n'
     '    readonly property Settings quickKeyStore: Settings { category: "MangoOSSpotlightQuickKeys"; property string keys: "{}" }\n'
     '    property var quickKeys: { try { return JSON.parse(quickKeyStore.keys); } catch (e) { return {}; } }\n'
     '    function setQuickKey(action, key) {\n'
     '        const next = Object.assign({}, quickKeys);\n'
     '        for (const name in next) if (next[name] === key) delete next[name];\n'
     '        if (key) next[action] = key; else delete next[action];\n'
     '        quickKeys = next;\n'
     '        quickKeyStore.keys = JSON.stringify(next);\n'
     '    }\n'
     '    // The action whose quick key the text starts with ("tm 20 min").\n'
     '    readonly property string quickAction: {\n'
     '        const word = input ? input.text.trim().split(/\\s+/)[0].toLowerCase() : "";\n'
     '        if (!word || scope !== Native.SpotlightModel.Everywhere) return "";\n'
     '        for (const name in quickKeys) if (quickKeys[name] === word) return name;\n'
     '        return "";\n'
     '    }\n'
     '    onQuickActionChanged: updateSearch()\n'),
    ('offline/plasmoids/org.kde.mac-tahoe-liquid-kde.launcher/contents/ui/SpotlightWindow.qml', 'Spotlight: quick keys (search)',
     '        matches.search(visible && !chat && !browsing ? input.text : "", visible && !chat && !browsing ? scope : Native.SpotlightModel.Everywhere);\n',
     '        if (visible && !chat && !browsing && quickAction.length) {\n'
     '            matches.search(quickAction, Native.SpotlightModel.Actions);   // MangoOS: quick key\n'
     '            return;\n'
     '        }\n'
     '        matches.search(visible && !chat && !browsing ? input.text : "", visible && !chat && !browsing ? scope : Native.SpotlightModel.Everywhere);\n'),
    ('offline/plasmoids/org.kde.mac-tahoe-liquid-kde.launcher/contents/ui/SpotlightWindow.qml', 'Spotlight: quick keys (import)',
     'import org.kde.mac.tahoe.launcher as Native\n',
     'import org.kde.mac.tahoe.launcher as Native\nimport QtCore\n'),
    # Spotlight runs at the display's rate and nothing is cut off: smooth
    # keyframes, the glass handed to KWin once a frame (not ~20 times), and
    # room at the window's sides for the stretch and the overshoot.
    ('offline/plasmoids/org.kde.mac-tahoe-liquid-kde.launcher/contents/ui/SpotlightWindow.qml', 'Spotlight: smooth keyframes',
     '    // A value along keyframes [[step, value], ...], straight between them.\n'
     '    function track(keys, t) {\n'
     '        if (t <= keys[0][0]) return keys[0][1];\n'
     '        for (let i = 1; i < keys.length; ++i) {\n'
     '            const a = keys[i - 1], b = keys[i];\n'
     '            if (t <= b[0]) return a[1] + (b[1] - a[1]) * (t - a[0]) / (b[0] - a[0]);\n'
     '        }\n'
     '        return keys[keys.length - 1][1];\n'
     '    }\n',
     '    // A value along keyframes [[step, value], ...] measured from a 30 fps\n'
     '    // recording: a smooth curve through them (monotone cubic, so it adds no\n'
     '    // bumps of its own), at rest before the first and after the last. Straight\n'
     '    // lines changed speed at every keyframe, a judder at 60 fps.\n'
     '    function track(keys, t) {\n'
     '        const n = keys.length;\n'
     '        if (t <= keys[0][0]) return keys[0][1];\n'
     '        if (t >= keys[n - 1][0]) return keys[n - 1][1];\n'
     '        let i = 1;\n'
     '        while (keys[i][0] < t) ++i;\n'
     '        const width = k => keys[k + 1][0] - keys[k][0];\n'
     '        const slope = k => (keys[k + 1][1] - keys[k][1]) / width(k);\n'
     '        const tangent = k => {\n'
     '            if (k <= 0 || k >= n - 1) return 0;\n'
     '            const a = slope(k - 1), b = slope(k);\n'
     '            if (a * b <= 0) return 0;\n'
     '            const w1 = 2 * width(k) + width(k - 1), w2 = width(k) + 2 * width(k - 1);\n'
     '            return (w1 + w2) / (w1 / a + w2 / b);\n'
     '        };\n'
     '        const h = width(i - 1);\n'
     '        if (h <= 0) return keys[i][1];\n'
     '        const s = (t - keys[i - 1][0]) / h, s2 = s * s, s3 = s2 * s;\n'
     '        return (2 * s3 - 3 * s2 + 1) * keys[i - 1][1] + (s3 - 2 * s2 + s) * h * tangent(i - 1)\n'
     '            + (3 * s2 - 2 * s3) * keys[i][1] + (s3 - s2) * h * tangent(i);\n'
     '    }\n'),
    ('offline/plasmoids/org.kde.mac-tahoe-liquid-kde.launcher/contents/ui/SpotlightWindow.qml', 'Spotlight: glass once a frame',
     '    readonly property Native.ControlGlass glass: Native.ControlGlass {\n'
     '        window: popup\n'
     '        surfaces: {\n',
     '    readonly property Native.ControlGlass glass: Native.ControlGlass {\n'
     '        id: glassControl\n'
     '        window: popup\n'
     "        // MangoOS: while Spotlight's shape is liquid, hand KWin its glass once a\n"
     '        // frame. Bound directly, the regions were rebuilt for every animated\n'
     '        // value (~20 times a frame), and KWin re-traced each one: the animation\n'
     '        // dropped to 15-30 fps. The input mask waits for the shape to settle.\n'
     '        maskWindow: !popup.liquid\n'
     '        property var frameSurfaces: []\n'
     '        readonly property FrameAnimation liquidFrames: FrameAnimation {\n'
     '            running: popup.liquid\n'
     '            onRunningChanged: glassControl.frameSurfaces = glassControl.computeSurfaces()\n'
     '            onTriggered: glassControl.frameSurfaces = glassControl.computeSurfaces()\n'
     '        }\n'
     '        surfaces: popup.liquid ? frameSurfaces : computeSurfaces()\n'
     '        function computeSurfaces() {\n'),
    ('offline/plasmoids/org.kde.mac-tahoe-liquid-kde.launcher/contents/ui/SpotlightWindow.qml', 'Spotlight: room at the sides (1)',
     '            width: canvas.width; height: popup.barHeight\n',
     '            width: canvas.width + popup.edgeRoom; height: popup.barHeight   // room for the overshoot\n'),
    ('offline/plasmoids/org.kde.mac-tahoe-liquid-kde.launcher/contents/ui/SpotlightWindow.qml', 'Spotlight: room at the sides (2)',
     '    readonly property int anchoredLeft: Math.round(kicker.searchAnchor.x - surfaceWidth * uiScale / 2)\n',
     "    // MangoOS: clear room on both sides of the bar, so the opening's stretch and\n"
     "    // the circles' overshoot aren't cut off at the window's edges.\n"
     '    readonly property real edgeRoom: Math.ceil(surfaceWidth * 0.05) + 16\n'
     '    readonly property int anchoredLeft: Math.round(kicker.searchAnchor.x - surfaceWidth * uiScale / 2 - edgeRoom * uiScale)\n'),
    ('offline/plasmoids/org.kde.mac-tahoe-liquid-kde.launcher/contents/ui/SpotlightWindow.qml', 'Spotlight: room at the sides (3)',
     '        width: Math.round(canvas.width * popup.uiScale)\n',
     '        width: Math.round((canvas.width + 2 * popup.edgeRoom) * popup.uiScale)\n'),
    ('offline/plasmoids/org.kde.mac-tahoe-liquid-kde.launcher/contents/ui/SpotlightWindow.qml', 'Spotlight: room at the sides (4)',
     '        Layout.minimumWidth: canvas.classicResults ? Math.round(canvas.classicWidth * popup.uiScale) : 0\n'
     '        Layout.maximumWidth: canvas.classicResults ? Math.round(canvas.classicWidth * popup.uiScale) : Infinity\n',
     '        Layout.minimumWidth: canvas.classicResults ? Math.round((canvas.classicWidth + 2 * popup.edgeRoom) * popup.uiScale) : 0\n'
     '        Layout.maximumWidth: canvas.classicResults ? Math.round((canvas.classicWidth + 2 * popup.edgeRoom) * popup.uiScale) : Infinity\n'),
    ('offline/plasmoids/org.kde.mac-tahoe-liquid-kde.launcher/contents/ui/SpotlightWindow.qml', 'Spotlight: room at the sides (5)',
     '        scale: popup.uiScale\n'
     '        transformOrigin: Item.TopLeft\n',
     '        x: Math.round(popup.edgeRoom * popup.uiScale)\n'
     '        scale: popup.uiScale\n'
     '        transformOrigin: Item.TopLeft\n'),
    # KWin re-found the separate pieces of a glass region by re-scanning every
    # piece per rectangle: 5-15 ms per update for shapes that animate (Spotlight
    # opening), so frames dropped. Same pieces, near-linear (verified on 15,944
    # shape sets, Spotlight's included: identical shapes, ~12x faster).
    ('offline/kwin-effects/acrylic-glass/src/roundedblurshape.h', 'fast glass islands (KWin)',
     '    QList<QRegion> islands;\n'
     '    for (const QRect &rect : region) {\n'
     '        QRegion island(rect);\n'
     '        for (qsizetype i = 0; i < islands.size();) {\n'
     '            QRegion neighbors;\n'
     '            for (const QRect &part : island) neighbors += part.adjusted(-1, -1, 1, 1);\n'
     '            if (!(neighbors & islands[i]).isEmpty()) {\n'
     '                island += islands.takeAt(i);\n'
     '                i = 0;\n'
     '            } else ++i;\n'
     '        }\n'
     '        islands.append(island);\n'
     '    }\n',
     '    const QList<QRegion> islands = blurRegionIslands(region);\n'),
    ('offline/kwin-effects/acrylic-glass/src/roundedblurshape.h', 'fast glass islands (KWin, function)',
     '// Recover each disconnected popup tile independently. Never replace a custom\n',
     '// MangoOS: find the separate pieces of a blur region in near-linear time. The\n'
     "// old search re-scanned every island for each of the region's rectangles\n"
     '// (quadratic or worse), which cost ~5-15 ms per update for shapes that\n'
     "// animate, such as Spotlight's liquid opening. Same 8-connected pieces.\n"
     'inline QList<QRegion> blurRegionIslands(const QRegion &region)\n'
     '{\n'
     '    const QList<QRect> rects(region.begin(), region.end());\n'
     '    const qsizetype count = rects.size();\n'
     '    QList<qsizetype> parent(count);\n'
     '    for (qsizetype i = 0; i < count; ++i) parent[i] = i;\n'
     '    const auto find = [&parent](qsizetype i) {\n'
     '        while (parent[i] != i) i = parent[i] = parent[parent[i]];\n'
     '        return i;\n'
     '    };\n'
     '    // QRegion keeps its rectangles sorted by top edge: a rectangle can only\n'
     '    // touch those still open at the row above it.\n'
     '    QList<qsizetype> open;\n'
     '    for (qsizetype i = 0; i < count; ++i) {\n'
     '        const QRect grown = rects[i].adjusted(-1, -1, 1, 1);\n'
     '        open.removeIf([&](qsizetype j) { return rects[j].bottom() < grown.top(); });\n'
     '        for (const qsizetype j : std::as_const(open)) {\n'
     '            if (grown.intersects(rects[j])) {\n'
     '                const qsizetype a = find(i), b = find(j);\n'
     '                if (a != b) parent[a] = b;\n'
     '            }\n'
     '        }\n'
     '        open.append(i);\n'
     '    }\n'
     '    QList<QRegion> islands;\n'
     '    QHash<qsizetype, qsizetype> index;\n'
     '    for (qsizetype i = 0; i < count; ++i) {\n'
     '        const qsizetype root = find(i);\n'
     '        auto it = index.find(root);\n'
     '        if (it == index.end()) {\n'
     '            it = index.insert(root, islands.size());\n'
     '            islands.append(QRegion());\n'
     '        }\n'
     '        islands[*it] += rects[i];\n'
     '    }\n'
     '    return islands;\n'
     '}\n'
     '\n'
     '// Recover each disconnected popup tile independently. Never replace a custom\n'),
    ('offline/kwin-effects/acrylic-glass/src/roundedblurshape.h', 'fast glass islands (KWin, includes)',
     '#include <optional>\n',
     '#include <optional>\n'
     '#include <QHash>\n'
     '#include <utility>\n'),
    ('offline/plasmoids/org.kde.mac-tahoe-liquid-kde.launcher/contents/ui/SpotlightWindow.qml', 'Spotlight: quick keys (button)',
     '                onClicked: if (filters.viewModel.activate(index)) popup.visible = false\n'
     '                DragHandler {\n'
     '                    target: null\n'
     '                    enabled: row.url.toString().length > 0\n',
     '                onClicked: if (filters.viewModel.activate(index)) popup.visible = false\n'
     '                // MangoOS: "Add quick keys" on each action, as macOS 26.\n'
     '                Controls.AbstractButton {\n'
     '                    id: quickKeys\n'
     '                    visible: popup.actionResults && !popup.smartSearch && popup.quickAction.length === 0\n'
     '                    readonly property string key: popup.quickKeys[row.model.display] || ""\n'
     '                    anchors.right: parent.right; anchors.rightMargin: 10\n'
     '                    anchors.verticalCenter: parent.verticalCenter\n'
     '                    width: keyEditor.visible ? 96 : keyText.implicitWidth + 20; height: 24\n'
     '                    hoverEnabled: true\n'
     '                    background: Rectangle {\n'
     '                        radius: 6\n'
     '                        color: quickKeys.hovered ? (popup.dark ? "#30ffffff" : "#18000000") : (popup.dark ? "#18ffffff" : "#0c000000")\n'
     '                    }\n'
     '                    contentItem: Item {\n'
     '                        SearchLabel {\n'
     '                            id: keyText\n'
     '                            visible: !keyEditor.visible\n'
     '                            anchors.centerIn: parent\n'
     '                            text: quickKeys.key || i18n("Add quick keys")\n'
     '                            color: popup.ink; opacity: quickKeys.key ? 0.9 : 0.55; font.pixelSize: 11\n'
     '                        }\n'
     '                        TextInput {\n'
     '                            id: keyEditor\n'
     '                            visible: false\n'
     '                            anchors.fill: parent; anchors.leftMargin: 8; anchors.rightMargin: 8\n'
     '                            verticalAlignment: TextInput.AlignVCenter\n'
     '                            color: popup.ink; font.pixelSize: 12; maximumLength: 8\n'
     '                            onAccepted: { popup.setQuickKey(row.model.display, text.trim().toLowerCase()); visible = false; input.forceActiveFocus(); }\n'
     '                            Keys.onEscapePressed: { visible = false; input.forceActiveFocus(); }\n'
     '                            onActiveFocusChanged: if (!activeFocus) visible = false\n'
     '                        }\n'
     '                    }\n'
     '                    onClicked: { keyEditor.text = quickKeys.key; keyEditor.visible = true; keyEditor.forceActiveFocus(); }\n'
     '                }\n'
     '                DragHandler {\n'
     '                    target: null\n'
     '                    enabled: row.url.toString().length > 0\n'),

    # Pointer colours (System Settings > Accessibility > Display): the
    # switcher sets the stock pointer at every light/dark change; keep the
    # user's recoloured copy (mangoos-pointer) instead.
    ("scripts/theme_switch.py", "keep the pointer colours (helper)",
     'def apply_cursortheme_live(theme: str) -> bool:\n',
     'def _mangoos_pointer(stock: str) -> str:\n'
     '    """MangoOS: the user\'s pointer colours (System Settings > Accessibility >\n'
     '    Display) live in a recoloured copy of the pointer theme; keep it."""\n'
     '    if not (_kread("mangoosrc", "Pointer", "OutlineColor") or _kread("mangoosrc", "Pointer", "FillColor")):\n'
     '        return stock\n'
     '    icons = Path.home() / ".icons"\n'
     '    made = sorted(icons.glob("MangoOS-Pointer-*/cursors"), key=lambda p: p.stat().st_mtime)\n'
     '    return made[-1].parent.name if made else stock\n'
     '\n'
     '\n'
     'def apply_cursortheme_live(theme: str) -> bool:\n'),
    ("scripts/theme_switch.py", "keep the pointer colours (config)",
     '        ("kcminputrc", "Mouse", "cursorTheme", cursor),\n',
     '        ("kcminputrc", "Mouse", "cursorTheme", _mangoos_pointer(cursor)),  # MangoOS: pointer colours\n'),
    ("scripts/theme_switch.py", "keep the pointer colours (live)",
     '    cursor = "MacTahoeLiquidKde"   # MangoOS: macOS keeps the black pointer in Dark mode\n',
     '    cursor = "MacTahoeLiquidKde"   # MangoOS: macOS keeps the black pointer in Dark mode\n'
     '    cursor = _mangoos_pointer(cursor)   # MangoOS: and the pointer colours from Accessibility > Display\n'),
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
