// SPDX-License-Identifier: GPL-3.0-or-later
// Keyboard, as on macOS Tahoe: key repeat, keyboard backlight (when the
// computer has one), Keyboard Shortcuts…, then Text Input with the input
// sources. Linux additions in macOS's style: what Caps Lock does, and Num
// Lock at startup. Backed by KWin's keyboard settings (kcminputrc, kxkbrc).
// Text Replacements… as on macOS (Replace / With, + and −, Done), typed by
// MangoOS's KWin plugin (effects/mangoos-textreplace) as keystrokes, so it
// works in boxes that don't take pasting; a switch in the sheet turns it on
// and off. Left out: the 🌐 key (PC keyboards have none) and Dictation.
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

    // ---- Text Replacements (mangoos-textreplacementsrc [TextReplacements], read by the KWin plugin) ------
    // A file of their own: in mangoosrc, where they used to be, the Dock and
    // Pantry (Qt's QSettings) took the list's quotes out when they saved, and
    // it read as empty after a restart. The KWin plugin moves an old list
    // over at login; this does too, in case System Settings is first.
    readonly property string replaceFile: "mangoos-textreplacementsrc"
    function parseReplacements(text) {
        try {
            const list = JSON.parse(text);
            if (Array.isArray(list))
                return list.filter(r => r && typeof r.replace === "string" && typeof r.with === "string");
        } catch (e) {}
        // As QSettings left it: [{replace:brb, with:be right back}, ...]
        const out = [];
        const item = /\{replace:([\s\S]*?), with:([\s\S]*?)\}(?=, \{replace:|\]\s*$)/g;
        let m;
        while ((m = item.exec(String(text).trim())) !== null)
            out.push({ replace: m[1], with: m[2] });
        return out;
    }
    function loadReplacements() {
        const saved = host.readConfig(replaceFile, "TextReplacements", "Items", "");
        if (saved !== "")
            return parseReplacements(saved);
        const old = parseReplacements(host.readConfig("mangoosrc", "TextReplacements", "Items", "[]"));
        if (old.length)
            host.writeConfig(replaceFile, "TextReplacements", "Items", JSON.stringify(old));
        return old;
    }
    property var replacements: loadReplacements()
    property bool replaceOn: host.readConfig(replaceFile, "TextReplacements", "Enabled",
                                             host.readConfig("mangoosrc", "TextReplacements", "Enabled", "true")) !== "false"
    // Sorted by Replace, as macOS's table; rows with no keyword aren't kept.
    function saveReplacements(list) {
        const kept = list.filter(r => r.replace.trim() !== "")
                         .sort((x, y) => x.replace.localeCompare(y.replace));
        host.writeConfig(replaceFile, "TextReplacements", "Items", JSON.stringify(kept));
        return kept;
    }
    function setReplaceOn(on) {
        replaceOn = on;
        host.writeConfig(replaceFile, "TextReplacements", "Enabled", on ? "true" : "false");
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
            QQC2.Button { text: i18n("Edit…"); onClicked: sourcesDialog.open() }
        }
        SettingsRow {
            label: ""
            separator: false
            QQC2.Button { text: i18n("Text Replacements…"); onClicked: replacementsDialog.open() }
        }
    }

    // ---- Text Replacements sheet ----------------------------------------------------------------------
    // macOS's, measured off its 2× screenshot: a 470 × auto sheet, 20 pt in;
    // a table in a rounded frame (28 pt header, 24 pt rows, alternating, a
    // 24 pt + / − bar); a rule, then Done (64 × 24, blue) 20 pt from the edge.
    // MangoOS adds the switch to its left. Double-click a cell to edit it.
    QQC2.Popup {
        id: replacementsDialog
        parent: QQC2.Overlay.overlay
        anchors.centerIn: parent
        modal: true
        focus: true
        width: 470
        padding: 0
        closePolicy: QQC2.Popup.CloseOnEscape
        property var rows: []
        property int selected: -1
        property int editRow: -1
        readonly property color ink: Kirigami.Theme.textColor
        readonly property bool dark: Kirigami.ColorUtils.brightnessForColor(Kirigami.Theme.backgroundColor) === Kirigami.ColorUtils.Dark
        onOpened: { rows = page.replacements.slice(); selected = -1; editRow = -1; }
        onClosed: page.replacements = page.saveReplacements(rows)
        function commit() { page.replacements = page.saveReplacements(rows); }
        function setCell(i, key, value) {
            const r = rows.slice();
            r[i] = Object.assign({}, r[i], { [key]: value });
            rows = r;
        }
        function select(i) { selected = i; if (editRow !== i) editRow = -1; }
        QQC2.Overlay.modal: Rectangle { color: Qt.rgba(0, 0, 0, 0.18) }
        background: Kirigami.ShadowedRectangle {
            radius: 26
            color: replacementsDialog.dark ? "#2a2a2c" : "#ffffff"
            border.width: replacementsDialog.dark ? 1 : 0
            border.color: Qt.rgba(1, 1, 1, 0.12)
            shadow.size: 40
            shadow.yOffset: 12
            shadow.color: Qt.rgba(0, 0, 0, 0.3)
        }
        contentItem: ColumnLayout {
            spacing: 0
            // The table in its frame.
            Rectangle {
                Layout.fillWidth: true
                Layout.topMargin: 20
                Layout.leftMargin: 20
                Layout.rightMargin: 20
                Layout.preferredHeight: 28 + Math.min(table.count, 14) * 24 + 24
                radius: 10
                color: replacementsDialog.dark ? Qt.rgba(1, 1, 1, 0.05) : "#f0f0f0"
                clip: true
                ColumnLayout {
                    anchors.fill: parent
                    spacing: 0
                    Item {   // Replace (sorted ascending) | With
                        Layout.fillWidth: true
                        implicitHeight: 28
                        QQC2.Label { x: 8; anchors.verticalCenter: parent.verticalCenter; text: i18n("Replace"); font.pixelSize: 11; font.weight: Font.DemiBold }
                        Kirigami.Icon { x: parent.width / 2 - 34; anchors.verticalCenter: parent.verticalCenter; source: "arrow-up-symbolic"; implicitWidth: 9; implicitHeight: 9; opacity: 0.55 }
                        QQC2.Label { x: parent.width / 2 + 8; anchors.verticalCenter: parent.verticalCenter; text: i18n("With"); font.pixelSize: 11 }
                        Rectangle { anchors.bottom: parent.bottom; width: parent.width; height: 1; color: replacementsDialog.ink; opacity: 0.08 }
                    }
                    ListView {
                        id: table
                        Layout.fillWidth: true
                        Layout.fillHeight: true
                        clip: true
                        boundsBehavior: Flickable.StopAtBounds
                        model: replacementsDialog.rows
                        QQC2.ScrollBar.vertical: QQC2.ScrollBar {}
                        delegate: Rectangle {
                            id: rowItem
                            required property var modelData
                            required property int index
                            readonly property bool chosen: replacementsDialog.selected === index
                            readonly property bool editing: replacementsDialog.editRow === index
                            readonly property color textColor: chosen && !editing ? Kirigami.Theme.highlightedTextColor : replacementsDialog.ink
                            function startEditing() { replaceField.forceActiveFocus(); }
                            width: ListView.view.width
                            height: 24
                            color: chosen && !editing ? Kirigami.Theme.highlightColor
                                 : index % 2 ? (replacementsDialog.dark ? Qt.rgba(1, 1, 1, 0.02) : "#ececec")
                                             : (replacementsDialog.dark ? Qt.rgba(1, 1, 1, 0.05) : "#f6f6f6")
                            MouseArea {
                                anchors.fill: parent
                                onClicked: replacementsDialog.select(rowItem.index)
                                onDoubleClicked: mouse => {
                                    replacementsDialog.selected = rowItem.index;
                                    replacementsDialog.editRow = rowItem.index;
                                    (mouse.x < rowItem.width / 2 ? replaceField : withField).forceActiveFocus();
                                }
                            }
                            // Shown: the text, with … when it doesn't fit (as macOS's table).
                            QQC2.Label {
                                visible: !rowItem.editing
                                x: 10; width: rowItem.width / 2 - 18
                                anchors.verticalCenter: parent.verticalCenter
                                text: rowItem.modelData.replace
                                elide: Text.ElideRight
                                font.pixelSize: 13
                                color: rowItem.textColor
                            }
                            QQC2.Label {
                                visible: !rowItem.editing
                                x: rowItem.width / 2 + 10; width: rowItem.width / 2 - 20
                                anchors.verticalCenter: parent.verticalCenter
                                text: rowItem.modelData["with"]
                                elide: Text.ElideRight
                                font.pixelSize: 13
                                color: rowItem.textColor
                            }
                            // Edited: two fields in place.
                            QQC2.TextField {
                                id: replaceField
                                visible: rowItem.editing
                                x: 4; width: rowItem.width / 2 - 8; height: 22
                                anchors.verticalCenter: parent.verticalCenter
                                leftPadding: 6; rightPadding: 6; topPadding: 0; bottomPadding: 0
                                text: rowItem.modelData.replace
                                font.pixelSize: 13
                                background: Rectangle { radius: 3; color: Kirigami.Theme.backgroundColor; border.width: 2; border.color: Kirigami.Theme.highlightColor }
                                onEditingFinished: replacementsDialog.setCell(rowItem.index, "replace", text)
                                Keys.onTabPressed: withField.forceActiveFocus()
                                onAccepted: withField.forceActiveFocus()
                            }
                            QQC2.TextField {
                                id: withField
                                visible: rowItem.editing
                                x: rowItem.width / 2 + 4; width: rowItem.width / 2 - 8; height: 22
                                anchors.verticalCenter: parent.verticalCenter
                                leftPadding: 6; rightPadding: 6; topPadding: 0; bottomPadding: 0
                                text: rowItem.modelData["with"]
                                font.pixelSize: 13
                                background: Rectangle { radius: 3; color: Kirigami.Theme.backgroundColor; border.width: 2; border.color: Kirigami.Theme.highlightColor }
                                onEditingFinished: replacementsDialog.setCell(rowItem.index, "with", text)
                                Keys.onBacktabPressed: replaceField.forceActiveFocus()
                                onAccepted: { replacementsDialog.setCell(rowItem.index, "with", text); replacementsDialog.editRow = -1; replacementsDialog.commit(); }
                            }
                        }
                    }
                    Item {   // + and −
                        Layout.fillWidth: true
                        implicitHeight: 24
                        Rectangle { anchors.top: parent.top; width: parent.width; height: 1; color: replacementsDialog.ink; opacity: 0.08 }
                        Row {
                            anchors.verticalCenter: parent.verticalCenter
                            x: 4
                            QQC2.AbstractButton {
                                implicitWidth: 24; implicitHeight: 22
                                contentItem: QQC2.Label { text: "+"; font.pixelSize: 17; font.weight: Font.Light; horizontalAlignment: Text.AlignHCenter; verticalAlignment: Text.AlignVCenter }
                                onClicked: {
                                    replacementsDialog.rows = replacementsDialog.rows.concat([{ replace: "", "with": "" }]);
                                    const i = replacementsDialog.rows.length - 1;
                                    replacementsDialog.selected = i;
                                    replacementsDialog.editRow = i;
                                    table.positionViewAtEnd();
                                    Qt.callLater(() => { const d = table.itemAtIndex(i); if (d) d.startEditing(); });
                                }
                            }
                            Rectangle { width: 1; height: 14; anchors.verticalCenter: parent.verticalCenter; color: replacementsDialog.ink; opacity: 0.15 }
                            QQC2.AbstractButton {
                                implicitWidth: 24; implicitHeight: 22
                                enabled: replacementsDialog.selected >= 0
                                opacity: enabled ? 1 : 0.35
                                contentItem: QQC2.Label { text: "−"; font.pixelSize: 17; font.weight: Font.Light; horizontalAlignment: Text.AlignHCenter; verticalAlignment: Text.AlignVCenter }
                                onClicked: {
                                    const r = replacementsDialog.rows.slice();
                                    r.splice(replacementsDialog.selected, 1);
                                    replacementsDialog.rows = r;
                                    replacementsDialog.selected = -1;
                                    replacementsDialog.editRow = -1;
                                    replacementsDialog.commit();
                                }
                            }
                        }
                    }
                }
            }
            // The rule above the sheet's bottom bar.
            Rectangle { Layout.fillWidth: true; Layout.topMargin: 21; implicitHeight: 1; color: replacementsDialog.ink; opacity: replacementsDialog.dark ? 0.14 : 0.1 }
            Item {   // the bar's tint, under it (the bar is drawn over it, 64 pt tall)
                id: barTint
                Layout.fillWidth: true
                Layout.preferredHeight: 64
                Layout.bottomMargin: -64
                z: -1
            }
            RowLayout {
                Layout.fillWidth: true
                Layout.margins: 20
                spacing: 8
                // macOS tints the bar under the rule.
                Kirigami.ShadowedRectangle {
                    parent: barTint
                    anchors.fill: parent
                    color: replacementsDialog.dark ? Qt.rgba(0, 0, 0, 0.16) : Qt.rgba(0, 0, 0, 0.035)
                    corners.bottomLeftRadius: 26
                    corners.bottomRightRadius: 26
                }
                MacSwitch {
                    checked: page.replaceOn
                    onToggled: page.setReplaceOn(checked)
                }
                ColumnLayout {
                    spacing: 0
                    Layout.fillWidth: true
                    QQC2.Label { text: i18n("Replace as you type"); font.pixelSize: 13 }
                    QQC2.Label {
                        Layout.fillWidth: true
                        text: i18n("Click the suggestion to type it, key by key")
                        opacity: 0.55
                        font.pixelSize: 11
                        elide: Text.ElideRight
                    }
                }
                // macOS's default button: accent blue, 64 × 24, fully rounded.
                QQC2.AbstractButton {
                    implicitWidth: 64; implicitHeight: 24
                    onClicked: replacementsDialog.close()
                    background: Rectangle { radius: height / 2; color: parent.down ? Qt.darker(Kirigami.Theme.highlightColor, 1.15) : Kirigami.Theme.highlightColor }
                    contentItem: QQC2.Label { text: i18n("Done"); color: "white"; font.pixelSize: 13; horizontalAlignment: Text.AlignHCenter; verticalAlignment: Text.AlignVCenter }
                }
            }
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
