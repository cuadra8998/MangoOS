// SPDX-License-Identifier: GPL-3.0-or-later
// Displays, laid out as on macOS: drawings of the displays with the
// wallpaper on them (a laptop for a built-in screen on a machine with a
// battery, a monitor on a stand otherwise), then for the chosen display:
// Use as, brightness, the resolution list, colour profile, refresh rate,
// HDR and rotation; Advanced... and Night Shift... below. Reads and applies
// with kscreen-doctor (KWin); everything takes effect at once.
import QtQuick
import QtQuick.Controls as QQC2
import QtQuick.Layouts
import org.kde.kirigami as Kirigami
import org.kde.plasma.private.brightnesscontrolplugin as Brightness

SettingsPage {
    id: page
    title: i18n("Displays")

    property var outputs: []
    property int selected: 0
    readonly property var output: outputs[selected] || null
    readonly property var mode: output ? output.modes.find(m => m.id === output.currentModeId) : null
    readonly property bool builtIn: !!output && /^(eDP|LVDS|DSI)/.test(output.name)
    property bool hasBattery: false
    property bool showAll: false

    function read() {
        host.runAsync("kscreen-doctor", ["-j"], (code, out) => {
            try {
                const all = JSON.parse(out).outputs.filter(o => o.connected && o.enabled);
                all.sort((a, b) => (a.priority || 99) - (b.priority || 99));
                page.outputs = all;
                if (page.selected >= all.length) page.selected = 0;
            } catch (e) { page.outputs = []; }
        });
    }
    function apply(setting) {
        if (!output) return;
        host.runAsync("kscreen-doctor", ["output." + output.name + "." + setting], () => page.read());
    }
    function isBuiltIn(o) { return /^(eDP|LVDS|DSI)/.test(o.name); }
    function displayName(o) {
        if (!o) return "";
        if (isBuiltIn(o)) return i18n("Built-in Display");
        return o.name.replace(/-\d+$/, "").replace("DP", "DisplayPort");
    }

    // The wallpaper on the drawings, as on macOS.
    property string wallpaper: ""
    function readWallpaper() {
        const state = plasma('const d = desktops()[0]; d.currentConfigGroup = ["Wallpaper", "org.kde.image", "General"];'
            + 'print(JSON.stringify({ plugin: d.wallpaperPlugin, image: String(d.readConfig("Image", "")) }));');
        if (!state || state.plugin !== "org.kde.image") return;
        const entry = host.wallpapers().find(w => w.url === state.image || w.lightImage === state.image || w.darkImage === state.image);
        // Plasma may store a photo as a plain path; an Image needs a URL.
        const image = state.image.startsWith("/") ? "file://" + state.image : state.image;
        page.wallpaper = entry ? (page.dark && entry.dark ? entry.darkImage : entry.thumb) : image;
    }
    Component.onCompleted: {
        read();
        page.hasBattery = host.runText("sh", ["-c", "ls /sys/class/power_supply 2>/dev/null | grep -q '^BAT' && echo yes"]) === "yes";
        Qt.callLater(readWallpaper);
        host.runAsync("sh", ["-c", "find /usr/share/color/icc \"$HOME/.local/share/icc\" -iname '*.ic[cm]' 2>/dev/null | sort"],
                      (code, out) => page.profiles = out.split("\n").filter(p => p));
    }

    // ---- Resolutions: scaled sizes (macOS's list), or every real mode -------------------------
    // The default: 100%, or 150% / 200% on high-density screens.
    readonly property real defaultScale: !mode ? 1 : mode.size.width >= 3200 ? 2 : mode.size.width >= 2560 ? 1.5 : 1
    readonly property var scaledChoices: {
        if (!mode) return [];
        return [0.85, 1, 1.25, 1.5, 1.75, 2].filter(s => mode.size.width / s >= 1280)
            .map(s => ({ scale: s, width: Math.round(mode.size.width / s), height: Math.round(mode.size.height / s) }));
    }
    readonly property var allModes: {
        if (!output) return [];
        const seen = {};
        return output.modes.filter(m => { const k = m.size.width + "x" + m.size.height; if (seen[k]) return false; seen[k] = true; return true; })
            .sort((a, b) => b.size.width * b.size.height - a.size.width * a.size.height);
    }
    readonly property var rates: {
        if (!output || !mode) return [];
        const seen = {};
        return output.modes.filter(m => m.size.width === mode.size.width && m.size.height === mode.size.height)
            .filter(m => { const r = Math.round(m.refreshRate); if (seen[r]) return false; seen[r] = true; return true; })
            .sort((a, b) => b.refreshRate - a.refreshRate);
    }
    readonly property var rotations: [
        { value: 1, key: "normal", name: i18n("Standard") },
        { value: 2, key: "left", name: i18n("90°") },
        { value: 4, key: "inverted", name: i18n("180°") },
        { value: 8, key: "right", name: i18n("270°") },
    ]
    property var profiles: []

    Brightness.ScreenBrightnessControl { id: brightness; isSilent: true }

    // ---- A display drawing: laptop or monitor, the wallpaper on its screen ---------------------
    component DisplayDrawing: Item {
        id: drawing
        property bool laptop: false
        property real screenWidth: 120
        property real aspect: 16 / 9
        readonly property real screenHeight: screenWidth / aspect
        implicitWidth: laptop ? screenWidth * 1.18 : screenWidth + 8
        implicitHeight: laptop ? screenHeight + 14 : screenHeight + 22
        // Screen with its bezel.
        Rectangle {
            id: bezel
            anchors.horizontalCenter: parent.horizontalCenter
            width: drawing.screenWidth + 8; height: drawing.screenHeight + 8
            radius: drawing.laptop ? 6 : 4
            color: "#1c1c1e"
            border.color: Qt.rgba(1, 1, 1, 0.18)
            Rectangle {
                anchors.fill: parent
                anchors.margins: 4
                radius: 2
                clip: true
                color: Kirigami.Theme.highlightColor
                Image {
                    anchors.fill: parent
                    source: page.wallpaper
                    sourceSize: Qt.size(320, 200)
                    fillMode: Image.PreserveAspectCrop
                    asynchronous: true
                }
            }
        }
        // Laptop: the keyboard base, wider than the screen, with its notch.
        Rectangle {
            visible: drawing.laptop
            anchors.top: bezel.bottom
            anchors.horizontalCenter: parent.horizontalCenter
            width: drawing.implicitWidth; height: 7
            radius: 3
            gradient: Gradient {
                GradientStop { position: 0; color: "#d1d1d6" }
                GradientStop { position: 1; color: "#8e8e93" }
            }
            Rectangle { anchors.horizontalCenter: parent.horizontalCenter; width: parent.width * 0.16; height: 3; radius: 1.5; color: "#aeaeb2" }
        }
        // Monitor: neck and foot.
        Rectangle {
            visible: !drawing.laptop
            anchors.top: bezel.bottom
            anchors.horizontalCenter: parent.horizontalCenter
            width: drawing.screenWidth * 0.12; height: 12
            color: "#8e8e93"
        }
        Rectangle {
            visible: !drawing.laptop
            anchors.bottom: parent.bottom
            anchors.horizontalCenter: parent.horizontalCenter
            width: drawing.screenWidth * 0.36; height: 5
            radius: 2.5
            color: "#aeaeb2"
        }
    }

    // ---- Header: the displays ---------------------------------------------------------------------
    Item {
        Layout.fillWidth: true
        Layout.topMargin: 10
        implicitHeight: 196
        QQC2.Button {
            anchors.left: parent.left
            anchors.bottom: parent.bottom
            anchors.bottomMargin: 18
            visible: page.outputs.length > 1
            text: i18n("Arrange…")
            onClicked: host.openExternal("kcm_kscreen")
        }
        Row {
            anchors.horizontalCenter: parent.horizontalCenter
            anchors.bottom: parent.bottom
            spacing: 22
            Repeater {
                model: page.outputs
                delegate: Column {
                    id: tile
                    required property var modelData
                    required property int index
                    readonly property bool chosen: page.selected === index
                    spacing: 6
                    DisplayDrawing {
                        anchors.horizontalCenter: parent.horizontalCenter
                        laptop: page.isBuiltIn(tile.modelData) && page.hasBattery
                        // Bigger screens are drawn bigger, as on macOS.
                        screenWidth: Math.max(130, Math.min(190, (tile.modelData.sizeMM && tile.modelData.sizeMM.width ? tile.modelData.sizeMM.width : 340) / 2.4))
                        aspect: tile.modelData.size.width / Math.max(1, tile.modelData.size.height)
                        opacity: tile.chosen ? 1 : 0.75
                        TapHandler { onTapped: page.selected = tile.index }
                    }
                    QQC2.Label {
                        anchors.horizontalCenter: parent.horizontalCenter
                        text: page.displayName(tile.modelData)
                        font.weight: tile.chosen ? Font.DemiBold : Font.Normal
                        opacity: tile.chosen ? 1 : 0.6
                    }
                    // The pointer under the chosen display.
                    Rectangle {
                        anchors.horizontalCenter: parent.horizontalCenter
                        width: 12; height: 12
                        rotation: 45
                        color: page.dark ? Qt.rgba(1, 1, 1, 0.06) : Qt.rgba(0, 0, 0, 0.04)
                        opacity: tile.chosen ? 1 : 0
                    }
                }
            }
        }
    }

    // ---- Use as (several displays) and brightness (built-in) --------------------------------------
    SettingsGroup {
        visible: !!page.output && (page.outputs.length > 1 || page.builtIn)
        SettingsRow {
            visible: page.outputs.length > 1
            label: i18n("Use as")
            QQC2.ComboBox {
                implicitWidth: 180
                model: [i18n("Main display"), i18n("Extended display")]
                currentIndex: page.output && page.output.priority === 1 ? 0 : 1
                onActivated: if (currentIndex === 0) page.apply("priority.1")
            }
        }
        Repeater {
            model: page.builtIn ? brightness.displays : null
            delegate: SettingsRow {
                required property var model
                label: i18n("Brightness")
                separator: false
                RowLayout {
                    spacing: 8
                    Kirigami.Icon { implicitWidth: 14; implicitHeight: 14; source: "brightness-low-symbolic"; opacity: 0.7 }
                    QQC2.Slider {
                        implicitWidth: 240
                        from: 0; to: model.maxBrightness
                        value: model.brightness
                        onMoved: brightness.setBrightness(model.displayName, Math.round(value))
                    }
                    Kirigami.Icon { implicitWidth: 16; implicitHeight: 16; source: "brightness-high-symbolic"; opacity: 0.7 }
                }
            }
        }
    }

    // ---- Resolution list ---------------------------------------------------------------------------
    component ResolutionRow: QQC2.ItemDelegate {
        id: resRow
        property string text2
        property bool chosen: false
        Layout.fillWidth: true
        implicitHeight: 30
        leftPadding: 12; rightPadding: 12
        background: Rectangle {
            anchors.fill: parent
            anchors.leftMargin: 6; anchors.rightMargin: 6
            radius: 5
            color: Kirigami.Theme.textColor
            opacity: resRow.chosen ? 0.12 : resRow.hovered ? 0.05 : 0
        }
        contentItem: QQC2.Label { text: resRow.text2 }
    }
    SettingsGroup {
        visible: !!page.output
        Item { Layout.fillWidth: true; implicitHeight: 6 }
        Repeater {
            model: page.showAll ? [] : page.scaledChoices
            delegate: ResolutionRow {
                required property var modelData
                text2: modelData.width + " × " + modelData.height + (Math.abs(modelData.scale - page.defaultScale) < 0.01 ? "  " + i18n("(Default)") : "")
                chosen: !!page.output && Math.abs(page.output.scale - modelData.scale) < 0.01
                onClicked: page.apply("scale." + modelData.scale)
            }
        }
        Repeater {
            model: page.showAll ? page.allModes : []
            delegate: ResolutionRow {
                required property var modelData
                text2: modelData.size.width + " × " + modelData.size.height
                chosen: !!page.mode && page.mode.size.width === modelData.size.width && page.mode.size.height === modelData.size.height
                onClicked: page.apply("mode." + modelData.id)
            }
        }
        SettingsRow {
            label: i18n("Show all resolutions")
            separator: false
            QQC2.Switch { checked: page.showAll; onToggled: page.showAll = checked }
        }
    }

    // ---- Colour profile -------------------------------------------------------------------------------
    SettingsGroup {
        visible: !!page.output
        SettingsRow {
            label: i18n("Color profile")
            separator: false
            QQC2.ComboBox {
                implicitWidth: 220
                readonly property var choices: [{ name: i18n("Display Default"), source: "EDID" }, { name: "sRGB", source: "sRGB" }]
                    .concat(page.profiles.map(p => ({ name: p.split("/").pop().replace(/\.ic[cm]$/i, ""), source: "ICC", path: p })))
                model: choices.map(c => c.name)
                currentIndex: {
                    const path = page.output ? String(page.output.iccProfilePath || "") : "";
                    const i = choices.findIndex(c => c.path && c.path === path);
                    return i >= 0 ? i : 0;
                }
                onActivated: {
                    const c = choices[currentIndex];
                    if (c.path) page.apply("iccprofile." + c.path);
                    page.apply("colorProfileSource." + c.source);
                }
            }
        }
    }

    // ---- Refresh rate, HDR, rotation ---------------------------------------------------------------------
    SettingsGroup {
        visible: !!page.output
        SettingsRow {
            label: i18n("Refresh rate")
            QQC2.ComboBox {
                implicitWidth: 180
                model: page.rates.map(m => i18n("%1 Hertz", Math.round(m.refreshRate)))
                currentIndex: Math.max(0, page.rates.findIndex(m => Math.round(m.refreshRate) === Math.round(page.mode ? page.mode.refreshRate : 0)))
                onActivated: page.apply("mode." + page.rates[currentIndex].id)
            }
        }
        SettingsRow {
            // Only screens that can show HDR.
            visible: !!page.output && page.output.hdr !== undefined && page.output.hdr !== null
            label: i18n("High Dynamic Range")
            description: i18n("Automatically adjust the display to show high dynamic range content.")
            QQC2.Switch {
                checked: !!page.output && page.output.hdr === true
                onToggled: page.apply("hdr." + (checked ? "enable" : "disable"))
            }
        }
        SettingsRow {
            label: i18n("Rotation")
            separator: false
            QQC2.ComboBox {
                implicitWidth: 180
                model: page.rotations.map(r => r.name)
                currentIndex: Math.max(0, page.rotations.findIndex(r => r.value === (page.output ? page.output.rotation : 1)))
                onActivated: page.apply("rotation." + page.rotations[currentIndex].key)
            }
        }
    }

    RowLayout {
        Layout.alignment: Qt.AlignRight
        Layout.topMargin: 6
        spacing: 8
        QQC2.Button { text: i18n("Advanced…"); onClicked: host.openExternal("kcm_kscreen") }
        QQC2.Button { text: i18n("Night Shift…"); onClicked: nightShift.open() }
    }

    // ---- Night Shift ----------------------------------------------------------------------------------------
    Kirigami.Dialog {
        id: nightShift
        title: i18n("Night Shift")
        standardButtons: Kirigami.Dialog.Close
        padding: Kirigami.Units.largeSpacing
        preferredWidth: Kirigami.Units.gridUnit * 26

        // KWin Night Light: Active, Mode (0 sunset to sunrise, 2 custom
        // times, 3 always on), the custom times and the warmth.
        property string schedule: "off"
        property string from: "2200"
        property string to: "0700"
        property int warmth: 4500
        function kwin(key, fallback) { return host.runText("kreadconfig6", ["--file", "kwinrc", "--group", "NightColor", "--key", key, "--default", fallback]); }
        function write(key, value) { host.launch("kwriteconfig6", ["--notify", "--file", "kwinrc", "--group", "NightColor", "--key", key, String(value)]); }
        onOpened: {
            const active = kwin("Active", "false") === "true";
            const mode = Number(kwin("Mode", "0"));
            schedule = !active ? "off" : mode === 2 ? "custom" : mode === 3 ? "always" : "sunset";
            from = kwin("EveningBeginFixed", "2200");
            to = kwin("MorningBeginFixed", "0700");
            warmth = Number(kwin("NightTemperature", "4500"));
        }
        function setSchedule(value) {
            schedule = value;
            if (value === "off") { write("Active", false); return; }
            write("Mode", value === "custom" ? 2 : value === "always" ? 3 : 0);
            write("Active", true);
        }
        function hhmm(text) { return text.replace(":", "").padStart(4, "0"); }
        function clock(value) { return value.slice(0, 2) + ":" + value.slice(2, 4); }

        ColumnLayout {
            spacing: 12
            QQC2.Label {
                Layout.fillWidth: true
                wrapMode: Text.Wrap
                opacity: 0.7
                text: i18n("Night Shift shifts the colours of your display to the warmer end of the spectrum after dark. This may help you get a better night's sleep.")
            }
            GridLayout {
                columns: 2
                columnSpacing: 12
                rowSpacing: 10
                QQC2.Label { text: i18n("Schedule") }
                QQC2.ComboBox {
                    readonly property var keys: ["off", "sunset", "custom", "always"]
                    model: [i18n("Off"), i18n("Sunset to Sunrise"), i18n("Custom"), i18n("Always On")]
                    currentIndex: keys.indexOf(nightShift.schedule)
                    onActivated: nightShift.setSchedule(keys[currentIndex])
                }
                QQC2.Label { visible: nightShift.schedule === "custom"; text: i18n("From") }
                RowLayout {
                    visible: nightShift.schedule === "custom"
                    QQC2.TextField {
                        implicitWidth: 70
                        inputMask: "99:99"
                        text: nightShift.clock(nightShift.from)
                        onEditingFinished: { nightShift.from = nightShift.hhmm(text); nightShift.write("EveningBeginFixed", nightShift.from); }
                    }
                    QQC2.Label { text: i18n("to") }
                    QQC2.TextField {
                        implicitWidth: 70
                        inputMask: "99:99"
                        text: nightShift.clock(nightShift.to)
                        onEditingFinished: { nightShift.to = nightShift.hhmm(text); nightShift.write("MorningBeginFixed", nightShift.to); }
                    }
                }
                QQC2.Label { text: i18n("Colour temperature") }
                RowLayout {
                    QQC2.Label { text: i18n("Less Warm"); opacity: 0.6; font.pointSize: Kirigami.Theme.smallFont.pointSize }
                    QQC2.Slider {
                        implicitWidth: 180
                        // Warmer is a lower temperature: the slider runs the macOS way.
                        from: 6000; to: 2500
                        value: nightShift.warmth
                        onMoved: { nightShift.warmth = Math.round(value / 100) * 100; nightShift.write("NightTemperature", nightShift.warmth); }
                    }
                    QQC2.Label { text: i18n("More Warm"); opacity: 0.6; font.pointSize: Kirigami.Theme.smallFont.pointSize }
                }
            }
        }
    }
}
