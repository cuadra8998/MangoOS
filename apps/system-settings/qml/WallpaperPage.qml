// SPDX-License-Identifier: GPL-3.0-or-later
// Wallpaper, as on macOS Tahoe: the current wallpaper large at the top with
// how it fits the screen, then every wallpaper as thumbnails by source.
// A click changes it at once on the desktop and the lock screen; Plasma's
// image wallpaper fades into the new picture.
import QtQuick
import QtQuick.Controls as QQC2
import QtQuick.Dialogs
import QtQuick.Effects
import QtQuick.Layouts
import org.kde.kirigami as Kirigami

SettingsPage {
    id: page
    // "desktop": the desktop (and the lock screen too, while they are synced);
    // "lock": only the lock screen (Lock Screen > Lock Screen Wallpaper).
    property string target: "desktop"
    readonly property bool lockOnly: target === "lock"
    title: lockOnly ? i18n("Lock Screen Wallpaper") : i18n("Wallpaper")
    // "Use on Lock Screen": the lock screen follows the desktop (mangoosrc).
    property bool syncLock: host.readConfig("mangoosrc", "Appearance", "SyncLockWallpaper", "true") !== "false"

    property var all: []
    property string current: ""
    property string currentColor: ""
    property int fillMode: 2
    readonly property var groups: [
        { key: "MangoOS", title: i18n("Wallpapers") },
        { key: "More", title: i18n("More Wallpapers") },
        { key: "Pictures", title: i18n("Pictures") },
    ]
    readonly property var colors: ["#1c1c1e", "#3a3a3c", "#8e8e93", "#e5e5ea", "#0a84ff", "#5e5ce6", "#bf5af2", "#ff375f", "#ff9f0a", "#ffd60a", "#30d158", "#64d2ff"]
    // The current wallpaper, also when one of its versions is pinned.
    function owns(w, url) {
        return !!url && (w.url === url || w.lightImage === url || w.darkImage === url
                         || (w.variants || []).some(v => v.url === url || v.image === url));
    }
    // A time-of-day set's other still versions (Dawn, Dusk...).
    function variantOf(w, url) { return (w && w.variants || []).find(v => v.url === url || v.image === url) || null; }
    readonly property var currentEntry: all.find(w => owns(w, current)) || null
    // Light and dark wallpapers: follow the appearance, or keep one version.
    readonly property string appearance: !currentEntry ? "auto"
        : current === currentEntry.lightImage ? "light" : current === currentEntry.darkImage ? "dark"
        : variantOf(currentEntry, current) ? "v:" + variantOf(currentEntry, current).part : "auto"
    readonly property var appearances: [
        { name: i18n("Automatic"), key: "auto" },
        { name: i18n("Light (Still)"), key: "light" },
        { name: i18n("Dark (Still)"), key: "dark" },
    ].concat((currentEntry && currentEntry.variants || []).map(v => ({ name: i18n("%1 (Still)", v.part), key: "v:" + v.part, image: v.image })))
    function setAppearance(key) {
        const w = currentEntry;
        if (!w) return;
        const variant = appearances.find(a => a.key === key && a.image);
        setImage(variant ? variant.image : key === "light" ? w.lightImage : key === "dark" ? w.darkImage : w.url);
    }

    // macOS's choices and Plasma's fill modes.
    readonly property var fits: [
        { name: i18n("Fill Screen"), mode: 2 },
        { name: i18n("Fit to Screen"), mode: 1 },
        { name: i18n("Stretch to Fill Screen"), mode: 0 },
        { name: i18n("Centre Image"), mode: 6 },
        { name: i18n("Tile"), mode: 3 },
        { name: i18n("Tile Vertically"), mode: 4 },
        { name: i18n("Tile Horizontally"), mode: 5 },
    ]

    function lockRead(key, plugin, fallback) {
        const v = host.runText("kreadconfig6", ["--file", "kscreenlockerrc", "--group", "Greeter", "--group", "Wallpaper",
                                                "--group", plugin, "--group", "General", "--key", key]);
        return v === "" ? fallback : v;
    }
    function read() {
        if (lockOnly) {
            const plugin = host.runText("kreadconfig6", ["--file", "kscreenlockerrc", "--group", "Greeter", "--key", "WallpaperPlugin"]) || "org.kde.image";
            page.current = plugin === "org.kde.color" ? "" : lockRead("Image", "org.kde.image", "");
            page.currentColor = plugin === "org.kde.color" ? lockRead("Color", "org.kde.color", "") : "";
            page.fillMode = Number(lockRead("FillMode", "org.kde.image", "2"));
            return;
        }
        const state = plasma('const d = desktops()[0]; d.currentConfigGroup = ["Wallpaper", "org.kde.image", "General"];'
            + 'const image = d.readConfig("Image", ""); const fill = d.readConfig("FillMode", 2);'
            + 'd.currentConfigGroup = ["Wallpaper", "org.kde.color", "General"];'
            + 'print(JSON.stringify({ plugin: d.wallpaperPlugin, image: String(image), fill: Number(fill), color: String(d.readConfig("Color", "")) }));');
        if (!state) return;
        page.current = state.plugin === "org.kde.color" ? "" : state.image;
        page.currentColor = state.plugin === "org.kde.color" ? state.color : "";
        page.fillMode = state.fill;
    }

    // The same picture for the lock screen, as on macOS.
    // The login screen at boot follows the lock screen (copied to the system
    // by mangoos-login-wallpaper-sync), so both are written before it runs.
    function lockScreen(plugin, key, value) {
        host.runText("kwriteconfig6", ["--file", "kscreenlockerrc", "--group", "Greeter", "--key", "WallpaperPlugin", plugin]);
        host.runText("kwriteconfig6", ["--file", "kscreenlockerrc", "--group", "Greeter", "--group", "Wallpaper",
                                       "--group", plugin, "--group", "General", "--key", key, value]);
        host.launch("sh", ["-c", "PATH=\"$HOME/.local/bin:$PATH\"; exec \"$(command -v mangoos-login-wallpaper-sync || echo /usr/libexec/mangoos-login-wallpaper-sync)\""]);
    }

    function setImage(url) {
        page.current = url;
        page.currentColor = "";
        if (lockOnly) { lockScreen("org.kde.image", "Image", url); return; }
        host.plasmaScript('desktops().forEach(d => { d.wallpaperPlugin = "org.kde.image";'
            + 'd.currentConfigGroup = ["Wallpaper", "org.kde.image", "General"];'
            + 'd.writeConfig("Image", ' + JSON.stringify(url) + '); d.writeConfig("FillMode", ' + page.fillMode + '); });');
        if (syncLock) lockScreen("org.kde.image", "Image", url);
    }
    function setColor(color) {
        page.current = "";
        page.currentColor = color;
        if (lockOnly) { lockScreen("org.kde.color", "Color", color); return; }
        host.plasmaScript('desktops().forEach(d => { d.wallpaperPlugin = "org.kde.color";'
            + 'd.currentConfigGroup = ["Wallpaper", "org.kde.color", "General"];'
            + 'd.writeConfig("Color", ' + JSON.stringify(color) + '); });');
        if (syncLock) lockScreen("org.kde.color", "Color", color);
    }
    function setFill(mode) {
        page.fillMode = mode;
        if (lockOnly || syncLock)
            host.launch("kwriteconfig6", ["--file", "kscreenlockerrc", "--group", "Greeter", "--group", "Wallpaper",
                                          "--group", "org.kde.image", "--group", "General", "--key", "FillMode", String(mode)]);
        if (lockOnly) return;
        host.plasmaScript('desktops().forEach(d => { d.currentConfigGroup = ["Wallpaper", "org.kde.image", "General"];'
            + 'd.writeConfig("FillMode", ' + mode + '); });');
    }

    function setSync(on) {
        syncLock = on;
        host.writeConfig("mangoosrc", "Appearance", "SyncLockWallpaper", on ? "true" : "false");
        // Turning it on gives the lock screen the desktop's wallpaper now.
        if (on) {
            if (currentColor) lockScreen("org.kde.color", "Color", currentColor);
            else if (current) lockScreen("org.kde.image", "Image", current);
        }
    }

    Component.onCompleted: {
        read();
        // Build the list after the page shows (it reads every folder).
        Qt.callLater(() => page.all = host.wallpapers());
    }

    // ---- The current wallpaper ----------------------------------------------------------------
    SettingsGroup {
        Item {
            Layout.fillWidth: true
            implicitHeight: 132
            RowLayout {
                anchors.fill: parent
                anchors.margins: 14
                spacing: 16
                Rectangle {
                    implicitWidth: 168; implicitHeight: 104
                    radius: 10
                    color: page.currentColor || Qt.rgba(0.5, 0.5, 0.5, 0.2)
                    clip: true
                    Image {
                        anchors.fill: parent
                        visible: !page.currentColor
                        // The version on screen: pinned, or following the appearance.
                        readonly property bool showDark: !!page.currentEntry && page.currentEntry.dark
                            && (page.appearance === "dark" || (page.appearance === "auto" && page.dark))
                        source: !page.currentEntry ? "" : page.appearance.startsWith("v:") ? page.variantOf(page.currentEntry, page.current).image
                            : showDark ? page.currentEntry.darkImage
                            : page.appearance === "light" ? page.currentEntry.lightImage : page.currentEntry.thumb
                        sourceSize: Qt.size(336, 208)
                        fillMode: Image.PreserveAspectCrop
                        asynchronous: true
                    }
                }
                ColumnLayout {
                    Layout.fillWidth: true
                    spacing: 6
                    QQC2.Label {
                        Layout.fillWidth: true
                        font.weight: Font.DemiBold
                        elide: Text.ElideRight
                        text: page.currentColor ? i18n("Color") : page.currentEntry ? page.currentEntry.name : decodeURIComponent(page.current.split("/").filter(p => p).pop() || "")
                    }
                    QQC2.Label {
                        visible: !!page.currentEntry && page.currentEntry.dark
                        text: page.appearance === "auto" ? i18n("Changes with Light and Dark appearance")
                            : page.appearance === "light" ? i18n("Always the light version")
                            : page.appearance === "dark" ? i18n("Always the dark version")
                            : i18n("Always the %1 version", page.appearance.slice(2).toLowerCase())
                        opacity: 0.6
                        font.pointSize: Kirigami.Theme.smallFont.pointSize
                    }
                    RowLayout {
                    spacing: 8
                    MacComboBox {
                        visible: !!page.currentEntry && page.currentEntry.dark
                        model: page.appearances.map(a => a.name)
                        currentIndex: Math.max(0, page.appearances.findIndex(a => a.key === page.appearance))
                        onActivated: page.setAppearance(page.appearances[currentIndex].key)
                    }
                    MacComboBox {
                        visible: !page.currentColor
                        model: page.fits.map(f => f.name)
                        currentIndex: Math.max(0, page.fits.findIndex(f => f.mode === page.fillMode))
                        onActivated: page.setFill(page.fits[currentIndex].mode)
                    }
                    }
                }
            }
        }
    }

    SettingsGroup {
        visible: !page.lockOnly
        SettingsRow {
            label: i18n("Use on Lock Screen")
            description: page.syncLock ? i18n("The lock screen shows this wallpaper too")
                                       : i18n("The lock screen has its own wallpaper (Lock Screen settings)")
            separator: false
            MacSwitch { checked: page.syncLock; onToggled: page.setSync(checked) }
        }
    }

    // ---- Thumbnails by source -----------------------------------------------------------------
    component Thumb: Item {
        id: thumb
        property string source
        property color colour: "transparent"
        property string label
        property bool chosen: false
        signal picked()
        // Three to a row, filling the group's width (the window's width is fixed).
        property real tw: 120
        implicitWidth: tw; implicitHeight: Math.round(tw * 74 / 120) + 18
        Rectangle {
            id: frame
            width: thumb.tw; height: Math.round(thumb.tw * 74 / 120)
            radius: 9
            color: thumb.source ? Qt.rgba(0.5, 0.5, 0.5, 0.15) : thumb.colour
            border.width: thumb.chosen ? 3 : 0
            border.color: Kirigami.Theme.highlightColor
            Image {
                anchors.fill: parent
                anchors.margins: thumb.chosen ? 3 : 0
                visible: thumb.source !== ""
                source: thumb.source
                sourceSize: Qt.size(320, 198)
                fillMode: Image.PreserveAspectCrop
                asynchronous: true
                cache: true
                layer.enabled: true
                layer.effect: MultiEffect { maskEnabled: true; maskSource: thumbMask; maskThresholdMin: 0.5; maskSpreadAtMin: 1.0 }
            }
            Rectangle {
                id: thumbMask
                anchors.fill: parent
                anchors.margins: thumb.chosen ? 3 : 0
                radius: thumb.chosen ? 6 : 9
                visible: false
                layer.enabled: true
            }
            scale: hover.hovered ? 1.03 : 1
            Behavior on scale { NumberAnimation { duration: 120 } }
        }
        QQC2.Label {
            anchors.top: frame.bottom
            anchors.topMargin: 3
            width: frame.width
            horizontalAlignment: Text.AlignHCenter
            elide: Text.ElideRight
            text: thumb.label
            font.pointSize: Kirigami.Theme.smallFont.pointSize
            opacity: 0.75
        }
        HoverHandler { id: hover }
        TapHandler { onTapped: thumb.picked() }
    }

    Repeater {
        model: page.groups
        delegate: SettingsGroup {
            id: section
            required property var modelData
            readonly property var items: page.all.filter(w => w.group === modelData.key)
            visible: items.length > 0
            title: modelData.title
            Flow {
                Layout.fillWidth: true
                Layout.margins: 12
                spacing: 12
                Repeater {
                    model: section.items
                    delegate: Thumb {
                        required property var modelData
                        tw: Math.floor((parent.width - 24) / 3)
                        source: modelData.thumb
                        label: modelData.name
                        chosen: page.owns(modelData, page.current)
                        onPicked: page.setImage(modelData.url)
                    }
                }
            }
        }
    }

    // macOS 26: your own pictures come from a "Your Photos" section's Add Photo.
    SettingsGroup {
        title: i18n("Your Photos")
        SettingsRow {
            label: i18n("Use a photo or picture of your own")
            separator: false
            QQC2.Button {
                text: i18n("Add Photo…")
                onClicked: photoDialog.open()
            }
        }
    }

    SettingsGroup {
        title: i18n("Colors")
        Flow {
            Layout.fillWidth: true
            Layout.margins: 12
            spacing: 12
            Repeater {
                model: page.colors
                // Large circles, as macOS's colour wallpapers.
                delegate: Item {
                    id: swatch
                    required property string modelData
                    readonly property bool chosen: page.currentColor.toLowerCase() === modelData.toLowerCase()
                    width: 56; height: 56
                    Rectangle {
                        anchors.fill: parent
                        radius: width / 2
                        color: "transparent"
                        border.width: swatch.chosen ? 3 : 0
                        border.color: Kirigami.Theme.highlightColor
                    }
                    Rectangle {
                        anchors.centerIn: parent
                        width: swatch.chosen ? 46 : 52; height: width
                        radius: width / 2
                        color: swatch.modelData
                        border.width: 1
                        border.color: Qt.rgba(0, 0, 0, 0.1)
                        scale: swatchHover.hovered ? 1.05 : 1
                        Behavior on scale { NumberAnimation { duration: 120 } }
                    }
                    HoverHandler { id: swatchHover }
                    TapHandler { onTapped: page.setColor(swatch.modelData) }
                }
            }
        }
    }

    FileDialog {
        id: photoDialog
        title: i18n("Choose a Photo")
        nameFilters: [i18n("Pictures (*.jpg *.jpeg *.png *.webp)")]
        onAccepted: page.setImage(String(selectedFile))
    }
}
