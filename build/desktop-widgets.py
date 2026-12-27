#!/usr/bin/env python3
# COPYRIGHT AND PROVENANCE NOTICE
# Canonical source: https://github.com/lestercorderomurillo/macos-tahoe-liquid-kde
# STRIPPING REQUIRED NOTICES FROM DISTRIBUTED COPIES WILL VIOLATE THE LICENSE.
# A REWRITE BASED ON THIS IMPLEMENTATION STILL DRAWS ON TAHOE. CREDIT THE SOURCE.
#
# MangoOS, 2026-12-26: installs the desktop widgets Tahoe comes with
# (liquidglass-kde-widgets by jaxparrow07, GPL-3.0; packaged by Tahoe, see
# src/offline/desktop-widgets/README.md) for everyone, the way Tahoe's own
# installer stages them for one user (its desktop_widget_settings
# stage_configuration_route, run as is). Unlike Tahoe it ships none of
# Apple's fonts: the widgets' SF Pro and iOS faces are removed and each
# widget asks for Inter instead, as everything else in MangoOS does.
# Tahoe's archive in the image is repacked the same way, so its settings
# app never installs Apple's fonts either.
# Weather, as on macOS: it shows the weather where the computer is (from
# GeoClue, the system's location service, which asks the person first:
# mangoos-location-agent), and "Location Access Needed" until it may. A
# place typed in the widget's settings still wins. Its unit follows the region
# (°F for English, United States) unless one was picked.
import json
import os
import re
import shutil
import subprocess
import sys
import tempfile
from pathlib import Path

SRC = Path(sys.argv[1])
SCRIPTS = SRC / "src/scripts"
# (Both can be pointed elsewhere to try this outside an image build.)
ARCHIVE = Path(os.environ.get("MANGOOS_WIDGETS_ARCHIVE", SRC / "src/offline/desktop-widgets/liquidglass-kde-widgets.tar.zst"))
DEST = Path(os.environ.get("MANGOOS_WIDGETS_DEST", "/usr/share/plasma/plasmoids"))
PREFIX = "com.jaxparrow07.macoswidgets."
# Apple's faces; barlow (OFL) stays.
APPLE_FONT = re.compile(r"^(sf[_-]pro|ios_)", re.IGNORECASE)
LOADER = re.compile(r'FontLoader\s*\{\s*id:\s*(\w+);?\s*source:\s*Qt\.resolvedUrl\("\.\./fonts/([^"]+)"\)\s*\}')


def free_fonts(package: Path) -> None:
    fonts = package / "contents/fonts"
    apple = {f.name for f in fonts.glob("*") if APPLE_FONT.match(f.name)} if fonts.is_dir() else set()
    for qml in package.rglob("*.qml"):
        text = qml.read_text(encoding="utf-8")
        new = LOADER.sub(lambda m: (f'QtObject {{ id: {m.group(1)}; readonly property string name: "Inter" }}'
                                    if m.group(2) in apple else m.group(0)), text)
        if new != text:
            qml.write_text(new, encoding="utf-8")
    for name in apple:
        (fonts / name).unlink()
    left = [m.group(2) for q in package.rglob("*.qml") for m in LOADER.finditer(q.read_text()) if m.group(2) in apple]
    if left:
        sys.exit(f"!! {package.name} still loads {left}")


def edit(path: Path, old: str, new: str) -> None:
    text = path.read_text(encoding="utf-8")
    if old not in text:
        sys.exit(f"!! {path}: Tahoe's widget changed; MangoOS's edit no longer fits:\n{old}")
    path.write_text(text.replace(old, new, 1), encoding="utf-8")


def current_location(package: Path) -> None:
    contents = package / "contents"
    config = contents / "config/main.xml"
    edit(config, "<default>New York</default>", "<default></default>")
    edit(config, "<default>40.7128</default>", "<default>0</default>")
    edit(config, "<default>-74.0060</default>", "<default>0</default>")
    # The unit follows the region unless one was picked: Fahrenheit for
    # English (United States), Celsius elsewhere (-1: not picked).
    edit(config, """        <entry name="temperatureUnit" type="Int">
            <default>0</default>""", """        <entry name="temperatureUnit" type="Int">
            <default>-1</default>""")
    region_unit = '(Qt.locale().name === "en_US" ? 1 : 0)'
    edit(contents / "ui/main.qml", "        temperatureUnit: plasmoid.configuration.temperatureUnit\n",
         "        temperatureUnit: plasmoid.configuration.temperatureUnit >= 0 ? plasmoid.configuration.temperatureUnit : "
         + region_unit + "\n")
    general = contents / "ui/config/ConfigGeneral.qml"
    for hook in ("Component.onCompleted", "onModelChanged"):
        edit(general, f"                {hook}: currentIndex = root.cfg_temperatureUnit\n",
             f"                {hook}: currentIndex = root.cfg_temperatureUnit >= 0 ? root.cfg_temperatureUnit : {region_unit}\n")
    data = contents / "ui/components/WeatherData.qml"
    # Wind follows the temperature's unit: mph with °F, km/h with °C.
    edit(data, '"&wind_speed_unit=kmh" +', '"&wind_speed_unit=" + (temperatureUnit === 1 ? "mph" : "kmh") +')
    edit(data, 'property string windUnit: "km/h"', 'readonly property string windUnit: temperatureUnit === 1 ? "mph" : "km/h"')
    edit(data, "import QtQuick\n", "import QtQuick\nimport QtPositioning\nimport org.kde.plasma.workspace.dbus as DBus\n")
    edit(data, 'property string location: "New York"', 'property string location: ""')
    edit(data, "    property double _latitude: 0\n", """    // MangoOS: no place set means where the computer is.
    readonly property bool useCurrentLocation: location === "" && configLatitude === 0 && configLongitude === 0
    property bool locationNeeded: false
    property var _position: PositionSource {
        active: false
        name: "geoclue2"
        updateInterval: 1800000
        onPositionChanged: {
            const c = position.coordinate
            if (!c.isValid) return
            wd.locationNeeded = false
            wd._latitude = c.latitude
            wd._longitude = c.longitude
            wd._nameCurrentPlace()
            wd._fetchWeather()
        }
        onSourceErrorChanged: {
            if (sourceError === PositionSource.AccessError || sourceError === PositionSource.ClosedError) {
                wd.locationNeeded = true
                wd.isLoading = false
            } else if (sourceError !== PositionSource.NoError) {
                wd._scheduleRetry()
            }
        }
    }
    // MangoOS asks first (its Location Services alert), then GeoClue: GeoClue
    // itself answers anyone while its agent isn't up yet.
    function _locate() {
        isLoading = true
        errorMessage = ""
        const ask = DBus.SessionBus.asyncCall({service: "org.mangoos.LocationAgent", path: "/org/mangoos/LocationAgent",
            iface: "org.mangoos.LocationAgent", member: "Request", arguments: ["org.kde.plasmashell"], signature: "(s)"})
        ask.finished.connect(() => {
            if (ask.isError) {
                // Still waiting for the person: ask again (the alert stays up).
                if (String(ask.error).indexOf("NoReply") >= 0 || String(ask.error).indexOf("Timeout") >= 0) { wd._locate(); return }
                wd.locationNeeded = true
                wd.isLoading = false
                return
            }
            if (ask.value !== true) { wd.locationNeeded = true; wd.isLoading = false; return }
            wd._position.update(60000)
        })
    }
    // The town's name for the coordinates (OpenStreetMap's).
    function _nameCurrentPlace() {
        var xhr = new XMLHttpRequest()
        xhr.onreadystatechange = function() {
            if (xhr.readyState !== XMLHttpRequest.DONE || xhr.status !== 200) return
            try {
                var a = JSON.parse(xhr.responseText).address || {}
                cityName = a.city || a.town || a.village || a.municipality || a.county || cityName
            } catch (e) {}
        }
        xhr.open("GET", "https://nominatim.openstreetmap.org/reverse?format=json&zoom=10&lat=" + _latitude +
                 "&lon=" + _longitude + "&accept-language=" + Qt.locale().name.replace("_", "-"))
        // OpenStreetMap's policy: name the app (Qt's own "Mozilla/5.0" is refused).
        xhr.setRequestHeader("User-Agent", "MangoOS-Weather/1.0 (+https://github.com/cuadra8998/MangoOS)")
        xhr.send()
    }

    property double _latitude: 0
""")
    edit(data, """    function _refreshFromConfig() {
        _retryTimer.stop()
        _failCount = 0
""", """    function _refreshFromConfig() {
        _retryTimer.stop()
        _failCount = 0
        if (useCurrentLocation) {
            _latitude = 0
            _longitude = 0
            _locate()
            return
        }
""")
    edit(data, """    function _geocodeAndFetch() {
""", """    function _geocodeAndFetch() {
        if (useCurrentLocation) { _locate(); return }
""")
    main = contents / "ui/main.qml"
    for layout in ("smallLayout", "bigLayout", "wideLayout"):
        flag = {"smallLayout": "full.isSmall", "bigLayout": "full.isBig", "wideLayout": "full.isWide"}[layout]
        edit(main, f"            id: {layout}\n            visible: {flag}\n",
             f"            id: {layout}\n            visible: {flag} && !weatherData.locationNeeded\n")
    edit(main, """        MacSpinner {
""", """        // MangoOS: as macOS's Weather widget shows it until it may use
        // the location (measured on its first desktop: bold, centred, three
        // lines, the foreground at about 60%).
        Text {
            visible: weatherData.locationNeeded
            anchors.centerIn: parent
            width: Math.round(full.width * 0.62)
            horizontalAlignment: Text.AlignHCenter
            wrapMode: Text.WordWrap
            text: i18n("Location Access Needed")
            color: colors.weatherForeground
            opacity: 0.6
            font.family: sfRegular.name
            font.weight: Font.Bold
            font.pixelSize: Math.round(full._minSide * 0.105)
            lineHeight: 0.95
        }

        MacSpinner {
""")


def macos_type(staging: Path) -> None:
    """Inter runs lighter than SF Pro: where macOS's widgets are bold, these
    get Inter one step heavier (overlaid on macOS 26's first desktop: the
    Calendar's month, weekday letters and dates are bold, the month red and
    not spaced out; Photos' note is semibold)."""
    calendar = staging / (PREFIX + "calendar") / "contents/ui/main.qml"
    edit(calendar, """                    color: colors.todayAccent
                    font.family: sfRegular.name
                    font.pixelSize: full.labelSize
                    font.weight: Font.Normal
                    font.letterSpacing: 1""", """                    color: colors.isSolid ? colors.accentRed : colors.todayAccent
                    font.family: sfRegular.name
                    font.pixelSize: full.labelSize
                    font.weight: Font.Bold""")
    text = calendar.read_text(encoding="utf-8")
    if text.count("font.weight: Font.Normal") < 2:
        sys.exit("!! the Calendar's weights changed; MangoOS's edit no longer fits")
    calendar.write_text(text.replace("font.weight: Font.Normal", "font.weight: Font.Bold"), encoding="utf-8")
    # macOS's date columns run 0.12 of the widget apart (its margins 0.078).
    edit(calendar, """            anchors.margins: Math.round(full.height * 0.09)
            anchors.topMargin: Math.round(full.height * 0.14)""", """            anchors.margins: Math.round(full.height * 0.078)
            anchors.topMargin: Math.round(full.height * 0.14)""")
    photos = staging / (PREFIX + "photos") / "contents/ui/main.qml"
    edit(photos, "font.weight: Font.Bold", "font.weight: Font.DemiBold")
    # macOS's note: grey, its wording; its icon 0.39 of the widget's height.
    edit(photos, "opacity: colors.isSolid ? 1.0 : colors.photosPlaceholderOpacity",
         "opacity: colors.isSolid ? 0.55 : colors.photosPlaceholderOpacity")
    edit(photos, 'i18n("Photos will appear here when they are finished processing")',
         'i18n("Photos will appear here when they have finished processing")')
    edit(photos, "size: Math.round(Math.min(full.width, full.height) * 0.43)",
         "size: Math.round(Math.min(full.width, full.height) * 0.39)")


def macos_ink(package: Path) -> None:
    """After Tahoe's staging: its widget ink paints every label in one colour.
    While the widget is solid, macOS's Calendar keeps its red month and
    greyed weekend columns, and its weekday letters as bright as the dates."""
    calendar = package / "contents/ui/main.qml"
    edit(calendar, "                    baseColor: colors.isSolid ? colors.accentRed : colors.todayAccent\n",
         "                    baseColor: colors.isSolid ? colors.accentRed : colors.todayAccent\n"
         "                    color: colors.isSolid ? colors.accentRed : (glass?.useWidgetInk ? glass.widgetForeground : colors.todayAccent)\n")
    edit(calendar, "opacity: glass?.useWidgetInk ? ((root.isWeekendCol(index) ? 0.45 : 0.75) > 0 ? 1 : 0) : (root.isWeekendCol(index) ? 0.45 : 0.75)",
         "opacity: glass?.useWidgetInk && !colors.isSolid ? 1 : (root.isWeekendCol(index) ? 0.45 : 1.0)")
    edit(calendar, "opacity: glass?.useWidgetInk ? ((isWeekend ? 0.45 : 1.0) > 0 ? 1 : 0) : (isWeekend ? 0.45 : 1.0)",
         "opacity: glass?.useWidgetInk && !colors.isSolid ? 1 : (isWeekend ? 0.45 : 1.0)")


def macos_small_weather(package: Path) -> None:
    """After Tahoe's staging: macOS 26's small Weather widget (the user's
    reference): the place and arrow, the temperature in regular weight, and
    at the bottom the condition's symbol, the condition and "H:79° L:56°".
    Tahoe's has high/low arrows at the right and precipitation and wind."""
    main = package / "contents/ui/main.qml"
    text = main.read_text(encoding="utf-8")
    start = text.index("            WeatherIcon {\n                id: smallIcon")
    end = text.index("        // ── Big Square Layout")
    small = text[start:end]
    if "Precipitation" not in small or "smallHighLow" not in small:
        sys.exit("!! Tahoe's small Weather layout changed; MangoOS's edit no longer fits")
    text = text[:start] + """            Column {
                anchors.left: parent.left
                anchors.bottom: parent.bottom
                spacing: Math.round(full.labelSize * 0.1)

                WeatherIcon {
                    id: smallIcon
                    iconName: weatherData.iconNameForCode(weatherData.weatherCode, weatherData.isNight)
                    iconSet: colors.weatherIconSet
                    iconSize: Math.round(full.labelSize * 1.45)
                }
                NativeInk.AdaptiveWidgetText {
                    text: weatherData.condition
                    baseColor: colors.weatherForeground
                    font.family: sfRegular.name
                    font.pixelSize: full.labelSize
                    font.weight: Font.DemiBold
                    width: smallLayout.width
                    elide: Text.ElideRight
                }
                NativeInk.AdaptiveWidgetText {
                    text: i18n("H:%1° L:%2°", weatherData.highTemp, weatherData.lowTemp)
                    baseColor: colors.weatherForeground
                    font.family: sfRegular.name
                    font.pixelSize: full.labelSize
                    font.weight: Font.DemiBold
                }
            }
        }

""" + text[end:]
    main.write_text(text, encoding="utf-8")
    # The place in semibold, the temperature in regular weight, as macOS.
    edit(main, """                    font.pixelSize: Math.round(full.labelSize * 1.1)
                    font.weight: Font.Medium""", """                    font.pixelSize: Math.round(full.labelSize * 1.1)
                    font.weight: Font.DemiBold""")
    edit(main, """                font.pixelSize: full.labelSize * 4
                font.weight: Font.Thin""", """                font.pixelSize: full.labelSize * 3.6
                font.weight: Font.Normal""")


MENU = """    // MangoOS: macOS 26's widget menu (Apple's "Add and customize widgets on
    // Mac": Edit “Weather”, the sizes, Remove Widget, Edit Widgets…).
    readonly property var mangoosSizes: [[176, 176], [368, 176], [368, 368]]
    function mangoosContainer() {
        for (let p = root.parent; p; p = p.parent)
            if (p.layout && p.layout.positionItem && p.key !== undefined) return p
        return null
    }
    function mangoosResize(i) {
        const c = mangoosContainer()
        if (!c) return
        c.layout.releaseSpace(c)
        c.width = mangoosSizes[i][0]
        c.height = mangoosSizes[i][1]
        c.layout.positionItem(c)
        c.layout.save()
    }
    function mangoosSizeIs(i) {
        const c = mangoosContainer()
        return !!c && Math.abs(c.width - mangoosSizes[i][0]) < 8 && Math.abs(c.height - mangoosSizes[i][1]) < 8
    }
    PlasmaCore.Action { id: mangoosEdit; text: i18n("Edit “%1”", Plasmoid.title)
        onTriggered: settingsEntry.available ? settingsEntry.trigger() : Plasmoid.internalAction("configure").trigger() }
    PlasmaCore.Action { id: mangoosSep1; isSeparator: true }
    PlasmaCore.Action { id: mangoosSmall; text: i18n("Small"); onTriggered: root.mangoosResize(0) }
    PlasmaCore.Action { id: mangoosMedium; text: i18n("Medium"); onTriggered: root.mangoosResize(1) }
    PlasmaCore.Action { id: mangoosLarge; text: i18n("Large"); onTriggered: root.mangoosResize(2) }
    PlasmaCore.Action { id: mangoosSep2; isSeparator: true }
    PlasmaCore.Action { id: mangoosRemove; text: i18n("Remove Widget"); onTriggered: Plasmoid.internalAction("remove").trigger() }
    PlasmaCore.Action { id: mangoosSep3; isSeparator: true }
    PlasmaCore.Action { id: mangoosEditWidgets; text: i18n("Edit Widgets…"); onTriggered: Plasmoid.containment.corona.editMode = true }
    Plasmoid.contextualActions: [EDIT mangoosSmall, mangoosMedium, mangoosLarge, mangoosSep2, mangoosRemove, mangoosSep3, mangoosEditWidgets]
    Connections {
        target: Plasmoid
        function onContextualActionsAboutToShow() {
            // macOS ticks the widget's size (a checkmark, not a box).
            const sizes = [mangoosSmall, mangoosMedium, mangoosLarge]
            for (let i = 0; i < sizes.length; ++i)
                sizes[i].icon.name = root.mangoosSizeIs(i) ? "checkmark" : ""
            // Plasma's own entries are in macOS's menu already ("Edit Widgets…"
            // is Plasma's edit mode; MangoOS's desktop menu is Pantry's).
            for (const name of ["configure", "remove", "alternatives"]) {
                const a = Plasmoid.internalAction(name)
                if (a) a.visible = false
            }
            const editMode = Plasmoid.containment?.corona?.action("edit mode")
            if (editMode) editMode.visible = false
        }
    }
"""


def macos_widget_menu(package: Path, editable: bool) -> None:
    """After Tahoe's staging: the widget's right-click menu as macOS's."""
    main = package / "contents/ui/main.qml"
    text = main.read_text(encoding="utf-8")
    found = re.findall(r"^    Plasmoid\.contextualActions: \[[^\n]*\]\n", text, re.M)
    if len(found) != 1:
        sys.exit(f"!! {main}: Tahoe's widget menu changed; MangoOS's edit no longer fits")
    menu = MENU.replace("EDIT ", "mangoosEdit, mangoosSep1, " if editable else "")
    main.write_text(text.replace(found[0], menu), encoding="utf-8")


def main() -> None:
    sys.path.insert(0, str(SCRIPTS))
    from desktop_widget_settings import stage_configuration_route
    with tempfile.TemporaryDirectory(prefix="mangoos-widgets-") as tmp:
        staging = Path(tmp) / "pack"
        staging.mkdir()
        subprocess.run(["tar", "--zstd", "-xf", str(ARCHIVE), "-C", str(staging)], check=True)
        for package in sorted(staging.iterdir()):
            if package.name.startswith(PREFIX):
                free_fonts(package)
        current_location(staging / (PREFIX + "weather"))
        macos_type(staging)
        # Tahoe's own copy, without Apple's fonts.
        subprocess.run(["tar", "--zstd", "-cf", str(ARCHIVE), "-C", str(staging), "."], check=True)
        for package in sorted(staging.iterdir()):
            if not (package.name.startswith(PREFIX) and (package / "metadata.json").is_file()):
                continue
            stage_configuration_route(package)
            if package.name == PREFIX + "calendar":
                macos_ink(package)
            if package.name in (PREFIX + "calendar", PREFIX + "weather", PREFIX + "photos"):
                # macOS's Calendar widget has nothing to edit.
                macos_widget_menu(package, editable=package.name != PREFIX + "calendar")
            # Named as the person knows them ("Remove Calendar", the widget
            # list), without "macOS".
            meta = package / "metadata.json"
            info = json.loads(meta.read_text(encoding="utf-8"))
            plugin = info.get("KPlugin", {})
            for key in [k for k in plugin if k == "Name" or k.startswith("Name[")]:
                plugin[key] = re.sub(r"^macOS\s+", "", plugin[key])
            meta.write_text(json.dumps(info, ensure_ascii=False, indent=4) + "\n", encoding="utf-8")
            if package.name == PREFIX + "weather":
                macos_small_weather(package)
            if package.name == PREFIX + "photos":
                # macOS's note stays grey while the widget is solid.
                edit(package / "contents/ui/main.qml",
                     "opacity: glass?.useWidgetInk ? ((colors.isSolid ? 0.55 : colors.photosPlaceholderOpacity) > 0 ? 1 : 0) : (colors.isSolid ? 0.55 : colors.photosPlaceholderOpacity)",
                     "opacity: glass?.useWidgetInk && !colors.isSolid ? 1 : (colors.isSolid ? 0.55 : colors.photosPlaceholderOpacity)")
            target = DEST / package.name
            shutil.rmtree(target, ignore_errors=True)
            shutil.copytree(package, target)
            # Readable by everyone: copytree keeps the private temporary
            # folder's modes (drwx------), and Plasma, running as the
            # person, then can't see the widget at all.
            for path in [target, *target.rglob("*")]:
                if path.is_symlink():
                    continue
                path.chmod(0o755 if path.is_dir() else 0o644)
            print("   widget:", package.name)
    for name in ("calendar", "weather", "photos"):  # the new-desktop set (layout)
        if not (DEST / (PREFIX + name) / "metadata.json").is_file():
            sys.exit(f"!! missing widget {name}")
    private = [p for p in DEST.glob(PREFIX + "*") for p in [p, *p.rglob("*")]
               if not p.is_symlink() and not (p.stat().st_mode & (0o005 if p.is_dir() else 0o004)) == (0o005 if p.is_dir() else 0o004)]
    if private:
        sys.exit(f"!! widgets not readable by everyone: {private[:5]}")
    apple = [p for p in DEST.glob(PREFIX + "*/contents/fonts/*") if APPLE_FONT.match(p.name)]
    if apple:
        sys.exit(f"!! Apple fonts left: {apple}")


main()
