// MangoOS's desktop layout for new users. Plasma runs this the first time a
// user's desktop starts (it is the layout of MangoOS's look-and-feel), so a
// new account opens straight into MangoOS: the macOS-style menu bar on every
// display and the Mango wallpaper. There is no Plasma dock: the MangoOS Dock
// (its own app) is the Dock.
//
// Menu bar, left to right (as on macOS):
//   app menu (global menu) ... status icons, Notifications, privacy
//   capsules, cellular bars (only with a modem), Wi-Fi, Battery, Spotlight,
//   Control Center, privacy dot, clock
// plus the invisible launcher that opens Launchpad (from the Dock or F4).

// New accounts start on "Spirited Away" (MangoOS's own pixel art).
var wallpaper = "file:///usr/share/wallpapers/MangoOS-SpiritedAway/";

function add(panel, type) {
    if (!knownWidgetTypes.includes(type)) {
        print("MangoOS layout: widget not installed: " + type);
        return null;
    }
    return panel.addWidget(type);
}

var desks = desktops();
for (var d = 0; d < desks.length; d++) {
    desks[d].wallpaperPlugin = "org.kde.image";
    desks[d].currentConfigGroup = ["Wallpaper", "org.kde.image", "General"];
    desks[d].writeConfig("Image", wallpaper);
}

for (var screen = 0; screen < screenCount; screen++) {
    var bar = new Panel("org.kde.panel");
    bar.location = "top";
    bar.screen = screen;
    bar.lengthMode = "fill";
    bar.floating = false;
    bar.hiding = "none";
    bar.height = 30;
    // Glass applets on a clear bar (what Tahoe's theme switcher keeps).
    var view = ConfigFile(ConfigFile("plasmashellrc", "PlasmaViews"), "Panel " + bar.id);
    view.writeEntry("floating", 0);
    view.writeEntry("floatingApplets", 1);
    view.writeEntry("panelOpacity", 2);

    // Panel Colorizer hides the bar's own background.
    var colorizer = add(bar, "luisbocanegra.panel.colorizer");
    if (colorizer) {
        colorizer.currentConfigGroup = ["General"];
        colorizer.writeConfig("configureFromAllWidgets", false);
        colorizer.writeConfig("globalSettings", JSON.stringify({
            "nativePanel": {
                "background": { "enabled": false, "opacity": 0, "shadow": false },
                "floatingDialogs": true
            }
        }));
        colorizer.writeConfig("hideWidget", true);
    }

    add(bar, "org.kde.mac.tahoe.liquid.globalmenu");
    add(bar, "org.kde.plasma.panelspacer");

    // Apps' own status icons (Steam, Discord...) show directly, as on macOS.
    // Plasma's own Wi-Fi, Bluetooth, volume... applets are not loaded: the
    // MangoOS items and Control Center replace them. No overflow arrow.
    var tray = add(bar, "org.kde.plasma.systemtray");
    if (tray) {
        tray.currentConfigGroup = ["General"];
        tray.writeConfig("extraItems", "");
        tray.writeConfig("shownItems", "");
        tray.writeConfig("hiddenItems", "");
        tray.writeConfig("showAllItems", true);
        // KDE's screen sharing icon is left out: the indigo privacy capsule
        // stands for it, as on macOS.
        tray.writeConfig("disabledStatusNotifiers", "xdg-desktop-portal-kde");
        tray.writeConfig("knownItems", [
            "org.kde.plasma.notifications", "org.kde.plasma.bluetooth", "org.kde.plasma.brightness",
            "org.kde.plasma.volume", "org.kde.kdeconnect", "org.kde.plasma.vault", "org.kde.kscreen",
            "org.kde.plasma.battery", "org.kde.plasma.cameraindicator", "org.kde.plasma.clipboard",
            "org.kde.plasma.devicenotifier", "org.kde.plasma.dwellclicker", "org.kde.plasma.keyboardindicator",
            "org.kde.plasma.keyboardlayout", "org.kde.plasma.manage-inputmethod", "org.kde.plasma.mediacontroller",
            "org.kde.plasma.networkmanagement", "org.kde.plasma.printmanager", "org.kde.plasma.weather"
        ]);
        tray.writeConfig("iconSpacing", 3);
    }

    add(bar, "org.kde.mac-tahoe-liquid-kde.notifications");
    // No Bluetooth icon, as on macOS (it is in Control Center).
    // Microphone, camera and screen recording capsules, when in use.
    var pills = add(bar, "org.mangoos.privacy");
    if (pills) {
        pills.currentConfigGroup = ["General"];
        pills.writeConfig("part", "pills");
    }
    // Cellular bars beside Wi-Fi, as iOS 26 (hidden without a modem).
    add(bar, "org.mangoos.cellular");
    add(bar, "org.kde.mac-tahoe-liquid-kde.wifi");
    var battery = add(bar, "org.kde.mac-tahoe-liquid-kde.battery");
    if (battery) {
        battery.currentConfigGroup = ["General"];
        battery.writeConfig("showPercentage", false);  // macOS shows the icon alone
    }
    // The on-screen keyboard, hidden until System Settings > Menu Bar shows it.
    add(bar, "org.mangoos.keyboard");
    add(bar, "org.mangoos.spotlight");
    var controls = add(bar, "org.kde.mac-tahoe-liquid-kde.controlcenter");
    if (controls) {
        controls.currentConfigGroup = ["General"];
        controls.writeConfig("statusOrderRevision", 3);
        controls.writeConfig("showNotifications", false);
        controls.writeConfig("showWifi", true);
    }
    // The privacy dot after Control Center; 1 pt wide, it is also the
    // 1 pt gap before the clock.
    var dot = add(bar, "org.mangoos.privacy");
    if (dot) {
        dot.currentConfigGroup = ["General"];
        dot.writeConfig("part", "dot");
    }
    add(bar, "org.kde.plasma.marginsseparator");

    var clock = add(bar, "org.kde.plasma.digitalclock");
    if (clock) {
        clock.currentConfigGroup = ["Appearance"];
        clock.writeConfig("autoFontAndSize", "false");
        clock.writeConfig("fontFamily", "Inter");
        // Inter at 9: macOS's clock text is 0.71 of its status icons' height
        // (measured on macOS 26's menu bar); Inter at 9 gives that here (at 7,
        // a new account's clock came out 0.59, visibly small).
        clock.writeConfig("fontSize", 9);
        clock.writeConfig("fontWeight", 500);
        clock.writeConfig("showDate", "true");
        clock.writeConfig("use24hFormat", 1);
        clock.writeConfig("showSeconds", 0);
        clock.writeConfig("dateDisplayFormat", "BesideTime");
        clock.writeConfig("dateFormat", "custom");
        clock.writeConfig("customDateFormat", "ddd MMM d");
    }

    var clockGap = add(bar, "org.kde.plasma.panelspacer");
    if (clockGap) {
        clockGap.currentConfigGroup = ["General"];
        clockGap.writeConfig("expanding", "false");
        clockGap.writeConfig("length", 10);
    }

    // Launchpad: the launcher widget, invisible in the bar; it opens
    // Launchpad centred on screen (the Dock's Launchpad icon and F4 call it).
    var launcher = add(bar, "org.kde.mac-tahoe-liquid-kde.launcher");
    if (launcher) {
        launcher.currentConfigGroup = ["General"];
        launcher.writeConfig("icon", "view-app-grid");
        launcher.writeConfig("launcherPreset", 1);
        launcher.writeConfig("launcherPosition", 2);
    }
}

// Desktop widgets: the ones macOS 26 puts on a new account's desktop, laid
// out as it does (measured on its first desktop after Setup): small
// Calendar and Weather side by side at the top left, a medium (wide) Photos
// under them. macOS sizes widgets in points, whatever the screen: a small
// one overlaid on its frame is 176 here (11 cells of Plasma's 16 px desktop
// grid), with one cell between. (The screen size this script sees is the
// unscaled one, so it can't be worked out from the screen.)
// The widgets are Tahoe's (liquidglass-kde-widgets, packaged by
// https://github.com/lestercorderomurillo/macos-tahoe-liquid-kde).
// (MangoOS, 2026-12-26)
for (var d = 0; d < desks.length; d++) {
    if (desks[d].screen !== 0) continue;
    var gap = 16;
    var small = 176;
    var starter = [
        ["calendar", gap, gap, small, small],
        ["weather", 2 * gap + small, gap, small, small],
        ["photos", gap, 2 * gap + small, 2 * small + gap, small]
    ];
    for (var w = 0; w < starter.length; w++) {
        var type = "com.jaxparrow07.macoswidgets." + starter[w][0];
        if (!knownWidgetTypes.includes(type)) {
            print("MangoOS layout: widget not installed: " + type);
            continue;
        }
        desks[d].addWidget(type, starter[w][1], starter[w][2], starter[w][3], starter[w][4]);
    }
}
