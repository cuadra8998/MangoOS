// SPDX-License-Identifier: GPL-3.0-or-later
// Keyboard, as on macOS Tahoe: key repeat, keyboard backlight (when the
// computer has one), Keyboard Shortcuts…, then Text Input with the input
// sources. Linux additions in macOS's style: what Caps Lock does, and Num
// Lock at startup. Backed by KWin's keyboard settings (kcminputrc, kxkbrc).
// Left out: the 🌐 key (PC keyboards have none), Text Replacements and
// Dictation (nothing system-wide on Linux to back them).
import QtQuick
import QtQuick.Controls as QQC2
import QtQuick.Layouts
import org.kde.kirigami as Kirigami

SettingsPage {
    id: page
    title: i18n("Keyboard")

    function read(file, group, key, fallback) {
        const v = host.runText("kreadconfig6", ["--file", file, "--group", group, "--key", key]).trim();
        return v === "" ? fallback : v;
    }
    function write(file, group, key, value, then) {
        host.runAsync("kwriteconfig6", ["--file", file, "--group", group, "--key", key, "--notify", String(value)], () => { if (then) then(); });
    }

    // ---- Key repeat ---------------------------------------------------------------------------------------
    // macOS's slider stops: Off, then slow to fast (keys per second); delay long to short (ms).
    readonly property var rates: [0, 2, 5, 10, 15, 25, 35, 50]
    readonly property var delays: [1000, 800, 600, 400, 250, 150]
    function nearest(list, value) {
        let best = 0;
        list.forEach((v, i) => { if (Math.abs(v - value) < Math.abs(list[best] - value)) best = i; });
        return best;
    }
    property bool repeatOn: read("kcminputrc", "Keyboard", "KeyRepeat", "repeat") === "repeat"
    property int rateIndex: repeatOn ? Math.max(1, nearest(rates, Number(read("kcminputrc", "Keyboard", "RepeatRate", 25)))) : 0
    property int delayIndex: nearest(delays, Number(read("kcminputrc", "Keyboard", "RepeatDelay", 600)))
    function setRate(i) {
        rateIndex = i;
        write("kcminputrc", "Keyboard", "KeyRepeat", i === 0 ? "nothing" : "repeat");
        if (i > 0) write("kcminputrc", "Keyboard", "RepeatRate", rates[i]);
    }
    function setDelay(i) { delayIndex = i; write("kcminputrc", "Keyboard", "RepeatDelay", delays[i]); }

    // ---- Keyboard backlight (Plasma's power management, only when there is one) -------------------------
    readonly property string kbdPath: "/org/kde/Solid/PowerManagement/Actions/KeyboardBrightnessControl"
    property int kbdMax: 0
    property int kbdValue: 0
    function kbd(method, args, then) {
        host.runAsync("qdbus-qt6", ["org.kde.Solid.PowerManagement", kbdPath, "org.kde.Solid.PowerManagement.Actions.KeyboardBrightnessControl." + method].concat(args || []),
                      (code, out) => { if (then && code === 0) then(out.trim()); });
    }
    Component.onCompleted: {
        kbd("keyboardBrightnessMax", [], max => { page.kbdMax = Number(max) || 0; kbd("keyboardBrightness", [], v => page.kbdValue = Number(v) || 0); });
        loadCatalog();
    }

    // ---- Caps Lock and Num Lock -------------------------------------------------------------------------
    readonly property var capsBase: [
        { name: i18n("Caps Lock"), option: "" },
        { name: i18n("Control"), option: "caps:ctrl_modifier" },
        { name: i18n("Escape"), option: "caps:escape" },
        { name: i18n("Backspace"), option: "caps:backspace" },
        { name: i18n("No Action"), option: "caps:none" },
    ]
    property var xkbOptions: read("kxkbrc", "Layout", "Options", "").split(",").filter(o => o)
    // What Caps Lock does: macOS's choices; KDE's own (set in its settings)
    // shown as themselves, not as plain Caps Lock.
    function isCapsOption(o) { return o.startsWith("caps:") || o === "ctrl:nocaps" || o === "ctrl:swapcaps"; }
    readonly property string capsOption: xkbOptions.find(o => isCapsOption(o)) || ""
    readonly property var capsChoices: capsBase.some(c => c.option === capsOption) ? capsBase
        : capsBase.concat([{ name: ({ "ctrl:nocaps": i18n("Control (KDE)"), "ctrl:swapcaps": i18n("Swap with Control") })[capsOption]
                                    || capsOption, option: capsOption }])
    readonly property int capsIndex: capsChoices.findIndex(c => c.option === capsOption)
    function setCaps(i) {
        const rest = xkbOptions.filter(o => !isCapsOption(o));
        if (capsChoices[i].option) rest.push(capsChoices[i].option);
        xkbOptions = rest;
        write("kxkbrc", "Layout", "ResetOldOptions", "true", () =>
            write("kxkbrc", "Layout", "Options", rest.join(","), reloadLayouts));
    }
    // kcminputrc NumLock: 0 on, 1 off, 2 leave as it was.
    readonly property var numChoices: [{ name: i18n("On"), v: 0 }, { name: i18n("Off"), v: 1 }, { name: i18n("Unchanged"), v: 2 }]
    property int numLock: Number(read("kcminputrc", "Keyboard", "NumLock", 2))

    // ---- Input sources (keyboard layouts) ------------------------------------------------------------------
    // Every layout and variant the system knows, from XKB's list.
    property var catalog: []          // [{ layout, variant, name }]
    property var layoutNames: ({})    // "us" -> "English (US)"
    function loadCatalog() {
        host.runAsync("cat", ["/usr/share/X11/xkb/rules/evdev.lst"], (code, out) => {
            const list = [], names = {};
            let section = "";
            for (const line of out.split("\n")) {
                if (line.startsWith("!")) { section = line.slice(1).trim(); continue; }
                const m = line.match(/^\s+(\S+)\s+(.*)$/);
                if (!m) continue;
                if (section === "layout") { names[m[1]] = m[2]; list.push({ layout: m[1], variant: "", name: m[2] }); }
                else if (section === "variant") {
                    const v = m[2].match(/^(\S+):\s+(.*)$/);
                    if (v) list.push({ layout: v[1], variant: m[1], name: v[2] });
                }
            }
            layoutNames = names;
            catalog = list.sort((a, b) => a.name.localeCompare(b.name));
        });
    }
    function sources() {
        const layouts = read("kxkbrc", "Layout", "LayoutList", "us").split(",");
        const variants = read("kxkbrc", "Layout", "VariantList", "").split(",");
        return layouts.filter(l => l).map((l, i) => ({ layout: l, variant: variants[i] || "" }));
    }
    property var inputSources: sources()
    function sourceName(s) {
        if (s.variant) {
            const found = catalog.find(c => c.layout === s.layout && c.variant === s.variant);
            if (found) return found.name;
        }
        return layoutNames[s.layout] || s.layout.toUpperCase();
    }
    function saveSources(list) {
        inputSources = list;
        write("kxkbrc", "Layout", "Use", "true", () =>
            write("kxkbrc", "Layout", "LayoutList", list.map(s => s.layout).join(","), () =>
                write("kxkbrc", "Layout", "VariantList", list.map(s => s.variant).join(","), reloadLayouts)));
    }
    // KWin reloads the keyboard on this signal (as Plasma's own Keyboard page sends).
    function reloadLayouts() {
        host.launch("dbus-send", ["--session", "--type=signal", "/Layouts", "org.kde.keyboard.reloadConfig"]);
    }

    // ---- Page --------------------------------------------------------------------------------------------
    SettingsGroup {
        // macOS 26: the two repeat sliders side by side, the name above each.
        SliderPairRow {
            separator: page.kbdMax > 0
            SliderCell {
                label: i18n("Key repeat rate")
                ticks: page.rates.length
                leftText: i18n("Off"); leftText2: i18n("Slow"); rightText: i18n("Fast")
                MacSliderBar {
                    from: 0; to: page.rates.length - 1; stepSize: 1
                    snapMode: QQC2.Slider.SnapAlways
                    value: page.rateIndex
                    onMoved: page.setRate(Math.round(value))
                }
            }
            SliderCell {
                label: i18n("Delay until repeat")
                ticks: page.delays.length
                leftText: i18n("Long"); rightText: i18n("Short")
                MacSliderBar {
                    enabled: page.rateIndex > 0
                    from: 0; to: page.delays.length - 1; stepSize: 1
                    snapMode: QQC2.Slider.SnapAlways
                    value: page.delayIndex
                    onMoved: page.setDelay(Math.round(value))
                }
            }
        }
        SettingsRow {
            visible: page.kbdMax > 0
            label: i18n("Keyboard brightness")
            separator: false
            MacSliderBar {
                implicitWidth: 240
                from: 0; to: page.kbdMax; stepSize: 1
                value: page.kbdValue
                onMoved: { page.kbdValue = value; page.kbd("setKeyboardBrightness", [String(value)]); }
            }
        }
    }

    SettingsGroup {
        SettingsRow {
            label: i18n("Caps Lock key")
            description: i18n("What the Caps Lock key does")
            MacComboBox {
                implicitWidth: 160
                model: page.capsChoices.map(c => c.name)
                currentIndex: page.capsIndex
                onActivated: page.setCaps(currentIndex)
            }
        }
        SettingsRow {
            label: i18n("Num Lock when the computer starts")
            separator: false
            MacComboBox {
                implicitWidth: 160
                model: page.numChoices.map(c => c.name)
                currentIndex: Math.max(0, page.numChoices.findIndex(c => c.v === page.numLock))
                onActivated: { page.numLock = page.numChoices[currentIndex].v; page.write("kcminputrc", "Keyboard", "NumLock", page.numLock); }
            }
        }
    }

    RowLayout {
        Layout.fillWidth: true
        Item { Layout.fillWidth: true }
        QQC2.Button { text: i18n("Keyboard Shortcuts…"); onClicked: applicationWindow().openSubpage("kcm_keys", i18n("Keyboard Shortcuts")) }
    }

    // ---- Text Input -----------------------------------------------------------------------------------
    SettingsGroup {
        title: i18n("Text Input")
        SettingsRow {
            label: i18n("Input Sources")
            description: page.inputSources.map(s => page.sourceName(s)).join(", ")
            separator: false
            QQC2.Button { text: i18n("Edit…"); onClicked: sourcesDialog.open() }
        }
    }

    // A macOS slider with tick marks and words at each end.
    // ---- Input Sources sheet --------------------------------------------------------------------------
    Kirigami.Dialog {
        id: sourcesDialog
        title: i18n("Input Sources")
        padding: 16
        preferredWidth: Kirigami.Units.gridUnit * 30
        standardButtons: Kirigami.Dialog.Ok
        property int selected: 0
        property bool adding: false
        onOpened: { selected = 0; adding = false; search.text = ""; }
        ColumnLayout {
            spacing: 10
            // The layouts in use; the first is the one used at login.
            SettingsGroup {
                visible: !sourcesDialog.adding
                Repeater {
                    model: page.inputSources
                    delegate: QQC2.ItemDelegate {
                        id: src
                        required property var modelData
                        required property int index
                        Layout.fillWidth: true
                        implicitHeight: 40
                        highlighted: sourcesDialog.selected === index
                        onClicked: sourcesDialog.selected = index
                        contentItem: RowLayout {
                            spacing: 10
                            Rectangle {
                                implicitWidth: 30; implicitHeight: 20; radius: 4
                                color: "transparent"; border.color: Kirigami.Theme.textColor; opacity: 0.7
                                QQC2.Label { anchors.centerIn: parent; text: src.modelData.layout.toUpperCase().slice(0, 3); font.pointSize: Kirigami.Theme.smallFont.pointSize }
                            }
                            QQC2.Label { Layout.fillWidth: true; text: page.sourceName(src.modelData); elide: Text.ElideRight }
                        }
                    }
                }
            }
            RowLayout {
                visible: !sourcesDialog.adding
                spacing: 4
                QQC2.Button { icon.name: "list-add-symbolic"; onClicked: { sourcesDialog.adding = true; search.forceActiveFocus(); } }
                QQC2.Button {
                    text: "−"      // the icon theme's remove symbol is a faint line
                    font.pixelSize: 18
                    enabled: page.inputSources.length > 1
                    onClicked: {
                        const list = page.inputSources.slice();
                        list.splice(sourcesDialog.selected, 1);
                        sourcesDialog.selected = 0;
                        page.saveSources(list);
                    }
                }
                Item { Layout.fillWidth: true }
                QQC2.Label {
                    text: i18n("Switch with Meta+Alt+K or the menu bar")
                    opacity: 0.55
                    font.pointSize: Kirigami.Theme.smallFont.pointSize
                }
            }
            // Adding one: search every layout.
            ColumnLayout {
                visible: sourcesDialog.adding
                spacing: 8
                Kirigami.SearchField { id: search; Layout.fillWidth: true }
                QQC2.ScrollView {
                    Layout.fillWidth: true
                    Layout.preferredHeight: Kirigami.Units.gridUnit * 16
                    ListView {
                        id: catalogView
                        clip: true
                        model: {
                            const q = search.text.trim().toLowerCase();
                            const used = page.inputSources.map(s => s.layout + "/" + s.variant);
                            return page.catalog.filter(c => !used.includes(c.layout + "/" + c.variant)
                                && (!q || c.name.toLowerCase().includes(q) || c.layout === q));
                        }
                        delegate: QQC2.ItemDelegate {
                            required property var modelData
                            width: ListView.view.width
                            text: modelData.name
                            onClicked: {
                                page.saveSources(page.inputSources.concat([{ layout: modelData.layout, variant: modelData.variant }]));
                                sourcesDialog.adding = false;
                            }
                        }
                    }
                }
                QQC2.Button { text: i18n("Cancel"); Layout.alignment: Qt.AlignRight; onClicked: sourcesDialog.adding = false }
            }
        }
    }
}
