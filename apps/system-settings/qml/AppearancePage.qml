// SPDX-License-Identifier: GPL-3.0-or-later
// Appearance, laid out as on macOS Tahoe: Auto / Light / Dark, Liquid
// Glass, the accent colour, icon & widget style, the folder colour
// (Pantry), sidebar icon size and what a click in the scroll bar does;
// then MangoOS's window style (buttons, shadows, glass, corners). Everything
// applies at once.
import QtQuick
import QtQuick.Controls as QQC2
import QtQuick.Layouts
import org.kde.kirigami as Kirigami

SettingsPage {
    id: page
    title: i18n("Appearance")

    property string mode: "dark"
    property string accent: ""

    // macOS accent colours; the first is the theme's automatic one.
    readonly property var accents: [
        // No override: the theme's own colour, which matches the wallpaper.
        { name: i18n("Automatic"), color: "", hint: i18n("Matches your wallpaper") },
        { name: i18n("Blue"), color: "#007aff", icons: "blue" },
        { name: i18n("Purple"), color: "#a550a7", icons: "purple" },
        { name: i18n("Pink"), color: "#f74f9e", icons: "pink" },
        { name: i18n("Red"), color: "#ff5257", icons: "red" },
        { name: i18n("Orange"), color: "#f7821b", icons: "orange" },
        { name: i18n("Yellow"), color: "#ffc600", icons: "yellow" },
        { name: i18n("Green"), color: "#62ba46", icons: "green" },
        { name: i18n("Graphite"), color: "#8c8c8c", icons: "gray" },
    ]

    function shell(cmd) {
        host.launch("sh", ["-c", "PATH=\"$HOME/.local/bin:$PATH\"; " + cmd]);
    }
    function reload() {
        const state = host.runJson("cat", [host.runText("sh", ["-c", "echo $HOME"]) + "/.local/state/mac-tahoe-liquid-kde/appearance.json"]);
        mode = state.preference || "dark";
        const rgb = host.readConfig("kdeglobals", "General", "AccentColor", "");
        if (!rgb) {
            accent = "";
        } else {
            const parts = rgb.split(",").map(n => Number(n));
            accent = parts.length >= 3
                ? "#" + parts.slice(0, 3).map(n => n.toString(16).padStart(2, "0")).join("")
                : (rgb.startsWith("#") ? rgb.toLowerCase() : "");
        }
    }
    // MangoOS-wide look, shared with Pantry (mangoosrc [Appearance]).
    property string folderColour: host.readConfig("mangoosrc", "Appearance", "FolderColour", "")
    property string sidebarSize: host.readConfig("mangoosrc", "Appearance", "SidebarIconSize", "medium")
    property bool pageJumps: host.readConfig("kdeglobals", "KDE", "ScrollbarLeftClickNavigatesByPage", "true") !== "false"
    function setFolderColour(color) {
        folderColour = color;
        host.writeConfig("mangoosrc", "Appearance", "FolderColour", color);
    }
    function setSidebarSize(size) {
        sidebarSize = size;
        host.writeConfig("mangoosrc", "Appearance", "SidebarIconSize", size);
        applicationWindow().sidebarIconSize = size;
    }
    function setPageJumps(on) {
        pageJumps = on;
        host.writeConfig("kdeglobals", "KDE", "ScrollbarLeftClickNavigatesByPage", on ? "true" : "false");
    }
    // Read before the page shows (a tenth of a second), so it opens on the
    // real choices, never on placeholders that then change.
    Component.onCompleted: { reload(); readLookNow(); }

    // Tahoe's look options (icons, glass, window buttons, shadows...), read
    // and applied by mangoos-appearance with Tahoe's own code.
    property var look: ({ icons: "regular", glass: "clear", controls: "glassy", buttons: "left",
                          shadows: "medium", transparency: true, corners: true })
    property bool lookBusy: false
    readonly property var lookCommand: ["-c", "PATH=\"$HOME/.local/bin:$PATH\"; exec \"$(command -v mangoos-appearance || echo /usr/libexec/mangoos-appearance)\" \"$@\"", "mangoos-appearance"]
    function readLookNow() {
        try {
            const out = host.runText("sh", lookCommand.concat(["get"]));
            if (out) look = JSON.parse(out);
        } catch (e) { readLook(); }
    }
    function readLook() {
        host.runAsync("sh", lookCommand.concat(["get"]), (code, out) => {
            if (code === 0) {
                try { look = JSON.parse(out); } catch (e) {}
            }
        });
    }
    function setLook(key, value, argument, command) {
        const next = Object.assign({}, look);
        next[key] = value;
        look = next;
        lookBusy = true;
        host.runAsync("sh", lookCommand.concat([command || key, argument !== undefined ? argument : String(value)]), () => {
            lookBusy = false;
            // The sidebar follows the icon style too.
            if (key === "icons") applicationWindow().iconStyle = value;
            readLook();
        });
    }

    // Tinted icons set to Automatic take the accent's colour, as in macOS.
    function iconsFollowAccent() {
        host.runAsync("sh", lookCommand.concat(["accent-changed"]), () => readLook());
    }

    function setMode(value) {
        mode = value;
        shell("mac-tahoe-theme-switch " + value);
    }
    // The accent lives in two places: KDE's colours (Plasma, and apps when
    // they reload) and the Tahoe Kvantum theme (what apps draw with). Set
    // both, then tell running apps again once everything is written: KDE's
    // own notice can arrive before its file is complete, which made each
    // click show the previous colour.
    readonly property string kvantumFiles: "$HOME/.config/Kvantum/mac-tahoe-liquid-kde*/*.kvconfig"
    function kvantumHighlight(color) {
        return "for f in " + kvantumFiles + "; do [ -f \"$f\" ] && sed -i -E 's/^(inactive\\.)?highlight\\.color=.*/\\1highlight.color=" + color + "/' \"$f\"; done; ";
    }
    readonly property string renotify: "sleep 0.4; dbus-send --session --type=signal /KGlobalSettings org.kde.KGlobalSettings.notifyChange int32:0 int32:0"
    function setAccent(color) {
        accent = color;
        // The theme's own colour, kept the first time a fixed colour is chosen,
        // so Automatic can put it back.
        let original = host.readConfig("mangoosrc", "Appearance", "ThemeHighlight", "");
        if (!original) {
            original = host.runText("sh", ["-c", "grep -m1 '^highlight.color=' " + kvantumFiles + " 2>/dev/null | head -1 | cut -d= -f2"]);
            if (original) host.writeConfig("mangoosrc", "Appearance", "ThemeHighlight", original);
        }
        if (color) {
            // KDE applies the accent without saving it: save it here, so this
            // page and Tahoe's light/dark switches keep it.
            const rgb = [1, 3, 5].map(i => parseInt(color.substr(i, 2), 16)).join(",");
            host.writeConfig("kdeglobals", "General", "AccentColor", rgb);
            iconsFollowAccent();
            shell("plasma-apply-colorscheme --accent-color '" + color + "' >/dev/null 2>&1; " + kvantumHighlight(color) + renotify);
            return;
        }
        // Automatic: drop the accent override, re-apply the current scheme and
        // put the theme's own colour back.
        const scheme = host.readConfig("kdeglobals", "General", "ColorScheme", "");
        host.deleteConfig("kdeglobals", "General", "AccentColor");
        host.deleteConfig("kdeglobals", "General", "LastUsedCustomAccentColor");
        iconsFollowAccent();
        shell((scheme ? "plasma-apply-colorscheme BreezeDark >/dev/null 2>&1; plasma-apply-colorscheme '" + scheme + "' >/dev/null 2>&1; " : "")
              + (original ? kvantumHighlight(original) : "") + renotify);
    }

    // A small window for the Appearance pictures: light or dark.
    component MiniWindow: Rectangle {
        property bool darkWindow
        radius: 3
        color: darkWindow ? "#2c2c2e" : "#f5f5f7"
        Rectangle { x: 5; y: 5; width: parent.width * 0.55; height: 4; radius: 2; color: Kirigami.Theme.highlightColor }
        Rectangle { x: 5; y: 12; width: parent.width * 0.4; height: 3; radius: 1.5; color: darkWindow ? "#48484a" : "#d1d1d6" }
        Row {
            x: 5; anchors.bottom: parent.bottom; anchors.bottomMargin: 4
            spacing: 2
            Repeater { model: ["#ff5f57", "#febc2e", "#28c840"]; Rectangle { required property string modelData; width: 4; height: 4; radius: 2; color: modelData } }
        }
    }

    // ---- Appearance: window pictures, as on macOS ------------------------------------------
    component ModeTile: ColumnLayout {
        id: tile
        property string mode
        property string name
        readonly property bool chosen: page.mode === mode
        spacing: 5
        Rectangle {
            Layout.alignment: Qt.AlignHCenter
            implicitWidth: 78; implicitHeight: 52
            radius: 7
            border.width: tile.chosen ? 3 : 0
            border.color: Kirigami.Theme.highlightColor
            clip: true
            // A wallpaper, with a window on it: light, dark, or half and half for Auto.
            gradient: Gradient {
                GradientStop { position: 0; color: tile.mode === "dark" ? "#1b2a4a" : "#7fb2f0" }
                GradientStop { position: 1; color: tile.mode === "dark" ? "#0d1426" : "#3a78d4" }
            }
            Item {
                x: 12; y: 10; width: 56; height: 36
                MiniWindow { anchors.fill: parent; darkWindow: tile.mode === "dark"; visible: tile.mode !== "auto" }
                Item {
                    anchors.fill: parent
                    visible: tile.mode === "auto"
                    clip: true
                    MiniWindow { width: parent.width; height: parent.height; darkWindow: false }
                    Item {
                        x: parent.width / 2; width: parent.width / 2; height: parent.height
                        clip: true
                        MiniWindow { x: -parent.x; width: 56; height: 36; darkWindow: true }
                    }
                }
            }
            TapHandler { onTapped: page.setMode(tile.mode) }
        }
        QQC2.Label {
            Layout.alignment: Qt.AlignHCenter
            text: tile.name
            font.pointSize: Kirigami.Theme.smallFont.pointSize
            font.weight: tile.chosen ? Font.DemiBold : Font.Normal
            opacity: tile.chosen ? 1 : 0.7
        }
    }

    // ---- Liquid Glass: a pane of glass over the wallpaper, clear or tinted --------------------
    component GlassTile: ColumnLayout {
        id: glassTile
        property string glass
        property string name
        readonly property bool chosen: page.look.glass === glass
        spacing: 5
        Rectangle {
            Layout.alignment: Qt.AlignHCenter
            implicitWidth: 78; implicitHeight: 52
            radius: 7
            clip: true
            border.width: glassTile.chosen ? 3 : 0
            border.color: Kirigami.Theme.highlightColor
            gradient: Gradient {
                orientation: Gradient.Horizontal
                GradientStop { position: 0; color: "#2b54c9" }
                GradientStop { position: 0.55; color: "#7b4fd6" }
                GradientStop { position: 1; color: "#1c2f7a" }
            }
            Rectangle {
                x: 14; y: 12; width: 50; height: 28; radius: 9
                color: glassTile.glass === "tinted" ? Qt.rgba(0.12, 0.12, 0.2, 0.62) : Qt.rgba(1, 1, 1, 0.14)
                border.width: 1
                border.color: Qt.rgba(1, 1, 1, glassTile.glass === "tinted" ? 0.25 : 0.55)
            }
            TapHandler { onTapped: if (!glassTile.chosen) page.setLook("glass", glassTile.glass) }
        }
        QQC2.Label {
            Layout.alignment: Qt.AlignHCenter
            text: glassTile.name
            font.pointSize: Kirigami.Theme.smallFont.pointSize
            font.weight: glassTile.chosen ? Font.DemiBold : Font.Normal
            opacity: glassTile.chosen ? 1 : 0.7
        }
    }

    // ---- Icon & widget style: a sample app icon in each style -------------------------------
    component IconTile: ColumnLayout {
        id: iconTile
        property string style
        property string name
        readonly property bool chosen: page.look.icons === style
        spacing: 5
        Rectangle {
            Layout.alignment: Qt.AlignHCenter
            implicitWidth: 38; implicitHeight: 38
            radius: 10
            color: "transparent"
            border.width: iconTile.chosen ? 2 : 0
            border.color: Kirigami.Theme.highlightColor
            Rectangle {
                anchors.centerIn: parent
                width: 30; height: 30; radius: 8
                color: iconTile.style === "dark" ? "#1c1c1e"
                     : iconTile.style === "clear" ? Qt.rgba(0.85, 0.85, 0.9, 0.35)
                     : iconTile.style === "glass" ? Qt.rgba(Kirigami.Theme.highlightColor.r, Kirigami.Theme.highlightColor.g, Kirigami.Theme.highlightColor.b, 0.55)
                     : "transparent"
                gradient: iconTile.style === "regular" ? defaultFill : null
                border.width: iconTile.style === "clear" || iconTile.style === "glass" ? 1 : 0
                border.color: Qt.rgba(1, 1, 1, 0.5)
                Gradient {
                    id: defaultFill
                    GradientStop { position: 0; color: "#5ac8fa" }
                    GradientStop { position: 1; color: "#007aff" }
                }
                // A little sun over a cloud, as macOS's sample icon.
                Rectangle {
                    x: 7; y: 7; width: 9; height: 9; radius: 4.5
                    color: iconTile.style === "regular" ? "#ffd60a" : iconTile.style === "dark" ? "#ffd60a" : "white"
                }
                Rectangle {
                    x: 9; y: 14; width: 15; height: 8; radius: 4
                    color: iconTile.style === "dark" ? "#8e8e93" : "white"
                }
            }
            TapHandler { onTapped: if (!iconTile.chosen) page.setLook("icons", iconTile.style) }
        }
        QQC2.Label {
            Layout.alignment: Qt.AlignHCenter
            text: iconTile.name
            font.pointSize: Kirigami.Theme.smallFont.pointSize
            font.weight: iconTile.chosen ? Font.DemiBold : Font.Normal
            opacity: iconTile.chosen ? 1 : 0.7
        }
    }

    SettingsGroup {
        SettingsRow {
            label: i18n("Appearance")
            separator: false
            RowLayout {
                spacing: 14
                ModeTile { mode: "auto"; name: i18n("Auto") }
                ModeTile { mode: "light"; name: i18n("Light") }
                ModeTile { mode: "dark"; name: i18n("Dark") }
            }
        }
        SettingsRow {
            label: i18n("Liquid Glass")
            description: i18n("Choose your preferred look for Liquid Glass.")
            separator: false
            RowLayout {
                spacing: 14
                GlassTile { glass: "clear"; name: i18n("Clear") }
                GlassTile { glass: "tinted"; name: i18n("Tinted") }
            }
        }
    }

    // ---- Theme -----------------------------------------------------------------------------------
    // A colour dot; the chosen one has a ring, and its name below.
    component Swatch: Item {
        id: swatch
        property color colour: "transparent"
        property bool multicolour: false
        property bool chosen: false
        property string name
        signal picked()
        implicitWidth: 24; implicitHeight: 24
        Rectangle {
            anchors.centerIn: parent
            width: 24; height: 24; radius: 12
            color: "transparent"
            border.width: swatch.chosen ? 2 : 0
            border.color: Kirigami.Theme.textColor
            opacity: 0.6
        }
        Rectangle {
            anchors.centerIn: parent
            width: 18; height: 18; radius: 9
            color: swatch.colour
            gradient: swatch.multicolour ? rainbow : null
            Gradient {
                id: rainbow
                orientation: Gradient.Horizontal
                GradientStop { position: 0.0; color: "#ff5257" }
                GradientStop { position: 0.35; color: "#ffc600" }
                GradientStop { position: 0.65; color: "#62ba46" }
                GradientStop { position: 1.0; color: "#007aff" }
            }
        }
        TapHandler { onTapped: swatch.picked() }
        HoverHandler { id: swatchHover }
        QQC2.ToolTip.visible: swatchHover.hovered
        QQC2.ToolTip.text: swatch.name
    }

    SettingsGroup {
        title: i18n("Theme")
        SettingsRow {
            label: i18n("Color")
            ColumnLayout {
                spacing: 3
                Row {
                    spacing: 8
                    Repeater {
                        model: page.accents
                        delegate: Swatch {
                            required property var modelData
                            colour: modelData.color || "transparent"
                            multicolour: !modelData.color
                            name: modelData.hint ? modelData.name + " – " + modelData.hint : modelData.name
                            chosen: page.accent === modelData.color
                            onPicked: page.setAccent(modelData.color)
                        }
                    }
                }
                QQC2.Label {
                    Layout.alignment: Qt.AlignRight
                    text: page.accents.find(a => a.color === page.accent)?.name || i18n("Custom")
                    opacity: 0.6
                    font.pointSize: Kirigami.Theme.smallFont.pointSize
                }
            }
        }
        SettingsRow {
            label: i18n("Icon & widget style")
            RowLayout {
                spacing: 12
                IconTile { style: "regular"; name: i18n("Default") }
                IconTile { style: "dark"; name: i18n("Dark") }
                IconTile { style: "clear"; name: i18n("Clear") }
                IconTile { style: "glass"; name: i18n("Tinted") }
            }
        }
        // macOS: Clear and Tinted icons can stay light or dark, or follow the
        // appearance (Auto).
        SettingsRow {
            visible: page.look.icons === "clear" || page.look.icons === "glass"
            label: ""
            RowLayout {
                spacing: 14
                Repeater {
                    model: [{ key: "light", name: i18n("Light") }, { key: "dark", name: i18n("Dark") }, { key: "auto", name: i18n("Auto") }]
                    delegate: QQC2.RadioButton {
                        required property var modelData
                        text: modelData.name
                        checked: (page.look.icon_appearance || "auto") === modelData.key
                        onToggled: if (checked) page.setLook("icon_appearance", modelData.key, undefined, "icon-appearance")
                    }
                }
            }
        }
        SettingsRow {
            // With Tinted icons this colour tints them too (macOS's "Icon,
            // widget & folder color"); Automatic follows the accent colour.
            readonly property bool tinted: page.look.icons === "glass"
            label: tinted ? i18n("Icon, widget & folder color") : i18n("Folder color")
            description: tinted ? "" : i18n("The color of folders in Pantry and on the desktop")
            separator: false
            MacComboBox {
                id: folderBox
                implicitWidth: 170
                readonly property var choices: [{ name: i18n("Automatic"), color: "", icons: "auto" }].concat(page.accents.filter(a => a.color))
                model: choices
                textRole: "name"
                currentIndex: parent.tinted
                    ? Math.max(0, choices.findIndex(c => c.icons === (page.look.color || "auto")))
                    : Math.max(0, choices.findIndex(c => c.color.toLowerCase() === page.folderColour.toLowerCase()))
                onActivated: {
                    page.setFolderColour(choices[currentIndex].color);
                    if (parent.tinted) page.setLook("color", choices[currentIndex].icons);
                }
                // A colour dot beside each name, as macOS's menu.
                delegate: QQC2.ItemDelegate {
                    required property var modelData
                    required property int index
                    width: folderBox.width
                    highlighted: folderBox.highlightedIndex === index
                    contentItem: RowLayout {
                        spacing: 8
                        Rectangle { implicitWidth: 12; implicitHeight: 12; radius: 6; color: modelData.color || Kirigami.Theme.highlightColor }
                        QQC2.Label { text: modelData.name; Layout.fillWidth: true }
                    }
                }
            }
        }
    }

    // ---- Windows ----------------------------------------------------------------------------------
    SettingsGroup {
        title: i18n("Windows")
        SettingsRow {
            label: i18n("Sidebar icon size")
            MacComboBox {
                implicitWidth: 170
                readonly property var keys: ["small", "medium", "large"]
                model: [i18n("Small"), i18n("Medium"), i18n("Large")]
                currentIndex: Math.max(0, keys.indexOf(page.sidebarSize))
                onActivated: page.setSidebarSize(keys[currentIndex])
            }
        }
        SettingsRow {
            label: i18n("Click in the scroll bar to")
            separator: false
            ColumnLayout {
                spacing: 2
                QQC2.RadioButton { text: i18n("Jump to the next page"); checked: page.pageJumps; onToggled: if (checked) page.setPageJumps(true) }
                QQC2.RadioButton { text: i18n("Jump to the spot that's clicked"); checked: !page.pageJumps; onToggled: if (checked) page.setPageJumps(false) }
            }
        }
    }

    // ---- Window style (MangoOS: no macOS equivalent) ---------------------------------------
    SettingsGroup {
        title: i18n("Window Style")
        SettingsRow {
            label: i18n("Window buttons")
            MacComboBox {
                implicitWidth: 170
                readonly property var keys: ["flat", "glassy"]
                model: [i18n("Flat"), i18n("Glassy")]
                currentIndex: Math.max(0, keys.indexOf(page.look.controls))
                onActivated: page.setLook("controls", keys[currentIndex])
            }
        }
        SettingsRow {
            label: i18n("Window buttons position")
            MacComboBox {
                implicitWidth: 170
                readonly property var keys: ["left", "right"]
                model: [i18n("Left"), i18n("Right")]
                currentIndex: Math.max(0, keys.indexOf(page.look.buttons))
                onActivated: page.setLook("buttons", keys[currentIndex])
            }
        }
        SettingsRow {
            label: i18n("Window shadows")
            description: i18n("Apps using GTK (such as Bazaar) keep medium shadows.")
            MacComboBox {
                implicitWidth: 170
                readonly property var keys: ["none", "soft", "medium", "hard"]
                model: [i18n("None"), i18n("Soft"), i18n("Medium"), i18n("Hard")]
                currentIndex: Math.max(0, keys.indexOf(page.look.shadows))
                onActivated: page.setLook("shadows", keys[currentIndex])
            }
        }
        SettingsRow {
            label: i18n("Glass material")
            description: i18n("Liquid Glass's two looks, or Tahoe's other materials.")
            MacComboBox {
                implicitWidth: 170
                readonly property var keys: ["clear", "tinted", "official", "water"]
                model: [i18n("Clear"), i18n("Tinted"), i18n("Golden Gate"), i18n("Water")]
                currentIndex: Math.max(0, keys.indexOf(page.look.glass))
                onActivated: page.setLook("glass", keys[currentIndex])
            }
        }
        SettingsRow {
            label: i18n("Transparency and blur")
            description: i18n("Glass behind menus, panels and windows.")
            MacSwitch {
                checked: page.look.transparency
                onToggled: page.setLook("transparency", checked, checked ? "on" : "off")
            }
        }
        SettingsRow {
            label: i18n("Rounded window corners")
            separator: false
            MacSwitch {
                checked: page.look.corners
                onToggled: page.setLook("corners", checked, checked ? "on" : "off")
            }
        }
    }

    // Still in Tahoe's own panels until MangoOS has native pages for them.
    SettingsGroup {
        title: i18n("More")
        Repeater {
            model: [
                { label: i18n("Desktop Widgets"), section: "desktop" },
                { label: i18n("Startup & Display"), description: i18n("OLED protection"), section: "startup" },
            ]
            delegate: SettingsRow {
                id: moreRow
                required property var modelData
                required property int index
                label: modelData.label
                description: modelData.description || ""
                separator: index > 0
                QQC2.Button {
                    text: i18n("Open…")
                    onClicked: host.launch("sh", ["-c", "PATH=\"$HOME/.local/bin:$PATH\" exec mac-tahoe-settings --section=" + moreRow.modelData.section])
                }
            }
        }
    }
}
