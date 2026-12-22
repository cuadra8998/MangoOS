// SPDX-License-Identifier: GPL-3.0-or-later
// macOS's Colors panel, as a colour well opens it (Accessibility > Display >
// Pointer): a small floating window with the five pickers along the top
// (wheel, sliders, palettes, image, pencils), the picker in the middle, and
// the current colour, the eyedropper and saved swatches along the bottom.
// Measured off macOS 26 (233 × 365 points under the title bar). Every
// change goes to the well straight away, as on macOS.
import QtQuick
import QtQuick.Controls as QQC2
import QtQuick.Layouts
import QtQuick.Window
import org.kde.kirigami as Kirigami

Window {
    id: panel
    required property var host
    // The colour shown; set it when a well opens the panel.
    property color currentColor: "black"
    // The user picked a colour (every change, as on macOS).
    signal picked(color color)

    // macOS names the panel after the pane that opened it. (A title holding
    // the app's name also keeps Qt from adding " — System Settings".)
    property string pane: i18n("Accessibility")
    title: i18n("Colors (%1 (System Settings))", pane)
    flags: Qt.Tool
    width: 233; height: 365
    minimumWidth: 233; minimumHeight: 330
    maximumWidth: 420
    color: Kirigami.Theme.backgroundColor
    readonly property bool dark: Kirigami.ColorUtils.brightnessForColor(Kirigami.Theme.backgroundColor) === Kirigami.ColorUtils.Dark
    readonly property color ink: Kirigami.Theme.textColor
    readonly property color hairline: dark ? Qt.rgba(1, 1, 1, 0.1) : Qt.rgba(0, 0, 0, 0.1)

    // The picker shown and the saved swatches stay between uses, as on macOS.
    property int mode: parseInt(host.readConfig("mangoosrc", "ColorPanel", "Mode", "2"))
    onModeChanged: host.writeConfig("mangoosrc", "ColorPanel", "Mode", String(mode))
    property var swatches: {
        const s = host.readConfig("mangoosrc", "ColorPanel", "Swatches", "");
        const list = s ? s.split(",") : [];
        while (list.length < 20) list.push("");
        return list.slice(0, 20);
    }
    function saveSwatch(i, c) {
        const list = swatches.slice();
        list[i] = c;
        swatches = list;
        host.writeConfig("mangoosrc", "ColorPanel", "Swatches", list.join(","));
    }

    function hex(c) {
        const h = v => ("0" + Math.round(v * 255).toString(16)).slice(-2);
        return "#" + h(c.r) + h(c.g) + h(c.b);
    }
    function choose(c) {
        currentColor = Qt.rgba(c.r, c.g, c.b, 1);
        picked(currentColor);
    }
    function openFor(c) {
        currentColor = c;
        show();
        raise();
        requestActivate();
    }

    // ---- the five pickers --------------------------------------------------
    Item {
        id: toolbar
        x: 0; y: 6
        width: parent.width; height: 28
        Row {
            anchors.centerIn: parent
            spacing: 1
            Repeater {
                model: 5
                Rectangle {
                    required property int index
                    width: 40; height: 28; radius: 7
                    color: panel.mode === index ? (panel.dark ? Qt.rgba(1, 1, 1, 0.1) : Qt.rgba(0, 0, 0, 0.07)) : "transparent"
                    ToolIcon {
                        anchors.centerIn: parent
                        kind: parent.index
                    }
                    MouseArea { anchors.fill: parent; onClicked: panel.mode = parent.index }
                    QQC2.ToolTip.visible: tipArea.containsMouse
                    QQC2.ToolTip.delay: 800
                    QQC2.ToolTip.text: [i18n("Color Wheel"), i18n("Color Sliders"), i18n("Color Palettes"),
                                        i18n("Image Palettes"), i18n("Pencils")][index]
                    MouseArea { id: tipArea; anchors.fill: parent; hoverEnabled: true; acceptedButtons: Qt.NoButton }
                }
            }
        }
    }

    // A toolbar picture, drawn rather than taken from Apple.
    component ToolIcon: Canvas {
        property int kind
        width: 20; height: 20
        onPaint: {
            const c = getContext("2d");
            c.reset();
            if (kind === 0) {                       // colour wheel
                for (let a = 0; a < 360; a += 4) {
                    c.beginPath();
                    c.moveTo(10, 10);
                    c.arc(10, 10, 9, (a - 1) * Math.PI / 180, (a + 5) * Math.PI / 180);
                    c.closePath();
                    c.fillStyle = Qt.hsva(((360 - a) % 360) / 360, 1, 1, 1);
                    c.fill();
                }
                const g = c.createRadialGradient(10, 10, 0, 10, 10, 9);
                g.addColorStop(0, "white");
                g.addColorStop(1, Qt.rgba(1, 1, 1, 0));
                c.fillStyle = g;
                c.beginPath(); c.arc(10, 10, 9, 0, 2 * Math.PI); c.fill();
            } else if (kind === 1) {                // sliders
                const cols = ["#ff3b30", "#34c759", "#0a84ff"];
                for (let i = 0; i < 3; i++) {
                    c.fillStyle = cols[i];
                    c.fillRect(1, 3 + i * 6, 18, 3);
                    c.fillStyle = "white";
                    c.strokeStyle = Qt.rgba(0, 0, 0, 0.35);
                    c.lineWidth = 0.75;
                    const x = [12, 6, 14][i];
                    c.beginPath(); c.arc(x, 4.5 + i * 6, 2.6, 0, 2 * Math.PI); c.fill(); c.stroke();
                }
            } else if (kind === 2) {                // palettes
                const cols = ["#ff3b30", "#ffcc00", "#34c759", "#0a84ff", "#af52de", "#ff9500", "#5ac8fa", "#8e8e93", "#1c1c1e"];
                c.fillStyle = panel.dark ? "#f2f2f2" : "#ffffff";
                c.strokeStyle = Qt.rgba(0, 0, 0, 0.3); c.lineWidth = 0.75;
                c.fillRect(1.5, 1.5, 17, 17); c.strokeRect(1.5, 1.5, 17, 17);
                for (let i = 0; i < 9; i++) {
                    c.fillStyle = cols[i];
                    c.fillRect(3 + (i % 3) * 5, 3 + Math.floor(i / 3) * 5, 4, 4);
                }
            } else if (kind === 3) {                // image
                const g = c.createLinearGradient(0, 2, 0, 18);
                g.addColorStop(0, "#f7b26b"); g.addColorStop(0.55, "#e0607e"); g.addColorStop(1, "#5b3f8f");
                c.fillStyle = g;
                c.fillRect(1, 3, 18, 14);
                c.fillStyle = "#2f2350";
                c.beginPath(); c.moveTo(1, 17); c.lineTo(7, 10); c.lineTo(11, 14); c.lineTo(14, 11); c.lineTo(19, 16); c.lineTo(19, 17); c.closePath(); c.fill();
                c.strokeStyle = Qt.rgba(0, 0, 0, 0.3); c.lineWidth = 0.75; c.strokeRect(1, 3, 18, 14);
            } else {                                // pencils
                const cols = ["#ff3b30", "#ff9500", "#ffcc00", "#34c759", "#0a84ff", "#af52de"];
                for (let i = 0; i < 6; i++) {
                    const x = 1.5 + i * 3;
                    c.fillStyle = cols[i];
                    c.fillRect(x, 7, 2.6, 12);
                    c.fillStyle = "#e9c99a";
                    c.beginPath(); c.moveTo(x, 7); c.lineTo(x + 1.3, 2); c.lineTo(x + 2.6, 7); c.closePath(); c.fill();
                    c.fillStyle = cols[i];
                    c.beginPath(); c.moveTo(x + 0.8, 3.6); c.lineTo(x + 1.3, 2); c.lineTo(x + 1.8, 3.6); c.closePath(); c.fill();
                }
            }
        }
    }

    // A boxed pop-up, as the Colors panel's own ("Apple", "RGB Sliders").
    component BoxPopup: QQC2.ComboBox {
        id: bp
        implicitHeight: 24
        leftPadding: 9; rightPadding: 24
        font.pixelSize: 13
        background: Rectangle {
            radius: 6
            color: panel.dark ? Qt.rgba(1, 1, 1, bp.pressed ? 0.16 : 0.1) : (bp.pressed ? "#e8e8e8" : "white")
            border.width: panel.dark ? 0 : 0.5
            border.color: Qt.rgba(0, 0, 0, 0.18)
        }
        // (a read-only TextInput: KDE's ComboBox asks its content for text positions)
        contentItem: TextInput {
            text: bp.displayText
            readOnly: true
            activeFocusOnPress: false
            selectByMouse: false
            font: bp.font
            color: panel.ink
            verticalAlignment: Text.AlignVCenter
            clip: true
        }
        indicator: Canvas {
            x: bp.width - 18; y: (bp.height - height) / 2
            width: 10; height: 14
            property color ink: panel.ink
            onInkChanged: requestPaint()
            onPaint: {
                const c = getContext("2d");
                c.reset();
                c.strokeStyle = ink; c.lineWidth = 1.4; c.lineCap = "round"; c.lineJoin = "round";
                c.beginPath();
                c.moveTo(2, 5); c.lineTo(5, 2); c.lineTo(8, 5);
                c.moveTo(2, 9); c.lineTo(5, 12); c.lineTo(8, 9);
                c.stroke();
            }
        }
    }

    Item {
        id: body
        anchors.left: parent.left; anchors.right: parent.right
        anchors.top: toolbar.bottom; anchors.topMargin: 8
        anchors.bottom: bottomBar.top

        // ---- Color Wheel
        Item {
            id: wheelPicker
            anchors.fill: parent
            visible: panel.mode === 0
            property real hue: 0
            property real sat: 0
            property real val: 1
            function fromColor() { hue = Math.max(0, panel.currentColor.hsvHue); sat = panel.currentColor.hsvSaturation; val = panel.currentColor.hsvValue; }
            Component.onCompleted: fromColor()
            // follow colours chosen elsewhere (another picker, a well), not
            // the wheel's own: hue and saturation are lost at black and white
            Connections {
                target: panel
                function onCurrentColorChanged() { if (!wheelArea.pressed && !brightness.pressed) wheelPicker.fromColor(); }
            }
            // The wheel is two native gradients (no per-pixel drawing, which
            // kept the app busy): the hues around, white fading out from the
            // middle, which is exactly HSB's saturation.
            Canvas {
                id: wheel
                readonly property real d: Math.min(parent.width - 32, parent.height - 40)
                width: d; height: d
                x: (parent.width - d) / 2; y: 4
                onPaint: {
                    const c = getContext("2d");
                    c.reset();
                    const r = width / 2;
                    if (r <= 0) return;
                    c.beginPath(); c.arc(r, r, r, 0, 2 * Math.PI); c.closePath();
                    const hues = c.createConicalGradient(r, r, 0);
                    ["#ff0000", "#ffff00", "#00ff00", "#00ffff", "#0000ff", "#ff00ff", "#ff0000"]
                        .forEach((col, i) => hues.addColorStop(i / 6, col));
                    c.fillStyle = hues; c.fill();
                    const white = c.createRadialGradient(r, r, 0, r, r, r);
                    white.addColorStop(0, "white"); white.addColorStop(1, Qt.rgba(1, 1, 1, 0));
                    c.fillStyle = white; c.fill();
                }
                onWidthChanged: requestPaint()
                // the brightness darkens the whole wheel, as on macOS
                Rectangle { anchors.fill: parent; radius: width / 2; color: "black"; opacity: 1 - parent.parent.val }
                Rectangle {
                    readonly property real a: parent.parent.hue * 2 * Math.PI
                    x: parent.width / 2 + Math.cos(a) * parent.parent.sat * parent.width / 2 - width / 2
                    y: parent.height / 2 - Math.sin(a) * parent.parent.sat * parent.height / 2 - height / 2
                    width: 8; height: 8; radius: 4
                    color: "transparent"
                    border.width: 1.5; border.color: "white"
                    Rectangle { anchors.fill: parent; anchors.margins: -1; radius: width / 2; color: "transparent"; border.width: 0.5; border.color: Qt.rgba(0, 0, 0, 0.5) }
                }
                MouseArea {
                    id: wheelArea
                    anchors.fill: parent
                    function at(m) {
                        const r = width / 2, dx = m.x - r, dy = m.y - r;
                        const w = parent.parent;
                        w.hue = ((Math.atan2(-dy, dx) / (2 * Math.PI)) + 1) % 1;
                        w.sat = Math.min(1, Math.sqrt(dx * dx + dy * dy) / r);
                        panel.choose(Qt.hsva(w.hue, w.sat, w.val, 1));
                    }
                    onPressed: m => at(m)
                    onPositionChanged: m => at(m)
                }
            }
            GradientSlider {
                id: brightness
                anchors.left: parent.left; anchors.right: parent.right
                anchors.leftMargin: 16; anchors.rightMargin: 16
                y: wheel.y + wheel.height + 12
                colorFrom: Qt.hsva(parent.hue, parent.sat, 0, 1)
                colorTo: Qt.hsva(parent.hue, parent.sat, 1, 1)
                value: parent.val
                onChangedTo: v => { parent.val = v; panel.choose(Qt.hsva(parent.hue, parent.sat, v, 1)); }
            }
        }

        // ---- Color Sliders
        ColumnLayout {
            anchors.fill: parent
            anchors.leftMargin: 16; anchors.rightMargin: 16
            visible: panel.mode === 1
            spacing: 4
            BoxPopup {
                id: sliderKind
                Layout.fillWidth: true
                model: [i18n("Gray Scale Slider"), i18n("RGB Sliders"), i18n("CMYK Sliders"), i18n("HSB Sliders")]
                currentIndex: 1
            }
            Item { implicitHeight: 6 }
            Repeater {
                model: [[i18n("Brightness")],
                        [i18n("Red"), i18n("Green"), i18n("Blue")],
                        [i18n("Cyan"), i18n("Magenta"), i18n("Yellow"), i18n("Black")],
                        [i18n("Hue"), i18n("Saturation"), i18n("Brightness")]][sliderKind.currentIndex]
                ColumnLayout {
                    required property int index
                    required property string modelData
                    Layout.fillWidth: true
                    spacing: 1
                    readonly property var range: {
                        const c = panel.currentColor, k = sliderKind.currentIndex, i = index;
                        if (k === 0) return [Qt.rgba(0, 0, 0, 1), Qt.rgba(1, 1, 1, 1), (c.r + c.g + c.b) / 3, 100];
                        if (k === 1) {
                            const lo = Qt.rgba(i === 0 ? 0 : c.r, i === 1 ? 0 : c.g, i === 2 ? 0 : c.b, 1);
                            const hi = Qt.rgba(i === 0 ? 1 : c.r, i === 1 ? 1 : c.g, i === 2 ? 1 : c.b, 1);
                            return [lo, hi, [c.r, c.g, c.b][i], 255];
                        }
                        if (k === 2) {
                            const cmyk = panel.toCmyk(c), lo = cmyk.slice(), hi = cmyk.slice();
                            lo[i] = 0; hi[i] = 1;
                            return [panel.fromCmyk(lo), panel.fromCmyk(hi), cmyk[i], 100];
                        }
                        const h = Math.max(0, c.hsvHue), s = c.hsvSaturation, v = c.hsvValue;
                        if (i === 0) return [Qt.hsva(0, 1, 1, 1), Qt.hsva(0.999, 1, 1, 1), h, 360];
                        if (i === 1) return [Qt.hsva(h, 0, v, 1), Qt.hsva(h, 1, v, 1), s, 100];
                        return [Qt.hsva(h, s, 0, 1), Qt.hsva(h, s, 1, 1), v, 100];
                    }
                    function set(v) {
                        const c = panel.currentColor, k = sliderKind.currentIndex, i = index;
                        v = Math.max(0, Math.min(1, v));
                        if (k === 0) panel.choose(Qt.rgba(v, v, v, 1));
                        else if (k === 1) panel.choose(Qt.rgba(i === 0 ? v : c.r, i === 1 ? v : c.g, i === 2 ? v : c.b, 1));
                        else if (k === 2) { const m = panel.toCmyk(c); m[i] = v; panel.choose(panel.fromCmyk(m)); }
                        else {
                            const h = Math.max(0, c.hsvHue), s = c.hsvSaturation, b = c.hsvValue;
                            panel.choose(Qt.hsva(i === 0 ? Math.min(v, 0.999) : h, i === 1 ? v : s, i === 2 ? v : b, 1));
                        }
                    }
                    QQC2.Label { text: modelData; font.pixelSize: 11; opacity: 0.85 }
                    RowLayout {
                        Layout.fillWidth: true
                        spacing: 8
                        GradientSlider {
                            Layout.fillWidth: true
                            hueTrack: sliderKind.currentIndex === 3 && index === 0
                            colorFrom: range[0]; colorTo: range[1]; value: range[2]
                            onChangedTo: v => set(v)
                        }
                        QQC2.TextField {
                            implicitWidth: 44
                            font.pixelSize: 11
                            horizontalAlignment: Text.AlignRight
                            text: Math.round(range[2] * range[3])
                            validator: IntValidator { bottom: 0; top: range[3] }
                            onEditingFinished: set(parseInt(text) / range[3])
                        }
                    }
                }
            }
            RowLayout {
                Layout.topMargin: 6
                Layout.fillWidth: true
                QQC2.Label { text: i18n("Hex Color #"); font.pixelSize: 11; Layout.fillWidth: true }
                QQC2.TextField {
                    implicitWidth: 72
                    font.pixelSize: 11
                    text: panel.hex(panel.currentColor).substr(1).toUpperCase()
                    validator: RegularExpressionValidator { regularExpression: /[0-9A-Fa-f]{0,6}/ }
                    onEditingFinished: if (text.length === 6) panel.choose(Qt.color("#" + text))
                }
            }
            Item { Layout.fillHeight: true }
        }

        // ---- Color Palettes (the one macOS opens with)
        Item {
            anchors.fill: parent
            visible: panel.mode === 2
            readonly property var palettes: [
                { name: "Apple", colors: [["Black", "#000000"], ["Blue", "#0433ff"], ["Brown", "#aa7942"], ["Cyan", "#00fdff"],
                                          ["Green", "#00f900"], ["Magenta", "#ff40ff"], ["Orange", "#ff9300"], ["Purple", "#942192"],
                                          ["Red", "#ff2600"], ["Yellow", "#fffb00"], ["White", "#ffffff"]] },
                { name: "Web Safe Colors", colors: (() => {
                    const out = [], v = ["00", "33", "66", "99", "CC", "FF"];
                    for (const r of v) for (const g of v) for (const b of v) out.push([r + g + b, "#" + r + g + b]);
                    return out;
                })() }
            ]
            RowLayout {
                id: paletteTop
                x: 16; width: parent.width - 32
                spacing: 8
                BoxPopup {
                    id: paletteKind
                    Layout.fillWidth: true
                    model: parent.parent.palettes.map(p => p.name)
                }
                // the palette's action button (its menu is not made yet)
                Rectangle {
                    width: 19; height: 19; radius: 9.5
                    color: "transparent"
                    border.width: 1.2; border.color: Qt.rgba(panel.ink.r, panel.ink.g, panel.ink.b, 0.75)
                    Row {
                        anchors.centerIn: parent
                        spacing: 2
                        Repeater { model: 3; Rectangle { width: 2.2; height: 2.2; radius: 1.1; color: panel.ink; opacity: 0.8 } }
                    }
                }
            }
            Kirigami.SearchField {
                id: paletteSearch
                x: 16; width: parent.width - 32
                anchors.top: paletteTop.bottom; anchors.topMargin: 10
                implicitHeight: 24
                font.pixelSize: 13
                placeholderText: i18n("Search")
            }
            Rectangle {
                id: paletteLine
                anchors.top: paletteSearch.bottom; anchors.topMargin: 9
                width: parent.width; height: 1
                color: panel.hairline
            }
            ListView {
                id: paletteList
                anchors.top: paletteLine.bottom; anchors.topMargin: 4
                anchors.bottom: parent.bottom
                anchors.left: parent.left; anchors.right: parent.right
                anchors.leftMargin: 9; anchors.rightMargin: 9
                clip: true
                boundsBehavior: Flickable.StopAtBounds
                QQC2.ScrollBar.vertical: QQC2.ScrollBar { policy: QQC2.ScrollBar.AsNeeded }
                model: parent.palettes[paletteKind.currentIndex].colors.filter(
                           c => !paletteSearch.text || c[0].toLowerCase().indexOf(paletteSearch.text.toLowerCase()) >= 0)
                delegate: Rectangle {
                    required property var modelData
                    width: paletteList.width - 10
                    height: 19
                    radius: 4
                    readonly property bool current: panel.hex(panel.currentColor) === modelData[1].toLowerCase()
                    color: current ? (panel.dark ? Qt.rgba(1, 1, 1, 0.12) : Qt.rgba(0, 0, 0, 0.08)) : "transparent"
                    Rectangle {
                        x: 15; anchors.verticalCenter: parent.verticalCenter
                        width: 15; height: 15; radius: 2
                        color: modelData[1]
                        border.width: 0.5; border.color: Qt.rgba(0.5, 0.5, 0.5, 0.5)
                    }
                    Text {
                        x: 39; anchors.verticalCenter: parent.verticalCenter
                        text: modelData[0]
                        font.pixelSize: 13
                        color: panel.ink
                    }
                    MouseArea { anchors.fill: parent; onClicked: panel.choose(Qt.color(modelData[1])) }
                }
            }
        }

        // ---- Image Palettes: the Spectrum picture
        Item {
            anchors.fill: parent
            visible: panel.mode === 3
            BoxPopup {
                id: imageKind
                x: 16; width: parent.width - 32
                model: [i18n("Spectrum")]
            }
            // The hues across; white over the top half, black over the bottom.
            Rectangle {
                id: spectrum
                anchors.top: imageKind.bottom; anchors.topMargin: 10
                anchors.left: parent.left; anchors.right: parent.right
                anchors.bottom: parent.bottom; anchors.bottomMargin: 8
                anchors.leftMargin: 16; anchors.rightMargin: 16
                function colorAt(x, y) {
                    const h = Math.max(0, Math.min(0.9999, x / width)), t = Math.max(0, Math.min(1, y / height));
                    // white at the top, the pure hue in the middle, black at the bottom
                    return t < 0.5 ? Qt.hsva(h, t * 2, 1, 1) : Qt.hsva(h, 1, 1 - (t - 0.5) * 2, 1);
                }
                gradient: Gradient {
                    orientation: Gradient.Horizontal
                    GradientStop { position: 0; color: "#ff0000" }
                    GradientStop { position: 1 / 6; color: "#ffff00" }
                    GradientStop { position: 2 / 6; color: "#00ff00" }
                    GradientStop { position: 3 / 6; color: "#00ffff" }
                    GradientStop { position: 4 / 6; color: "#0000ff" }
                    GradientStop { position: 5 / 6; color: "#ff00ff" }
                    GradientStop { position: 1; color: "#ff0000" }
                }
                Rectangle {
                    width: parent.width; height: parent.height / 2
                    gradient: Gradient {
                        GradientStop { position: 0; color: "white" }
                        GradientStop { position: 1; color: Qt.rgba(1, 1, 1, 0) }
                    }
                }
                Rectangle {
                    y: parent.height / 2
                    width: parent.width; height: parent.height - y
                    gradient: Gradient {
                        GradientStop { position: 0; color: Qt.rgba(0, 0, 0, 0) }
                        GradientStop { position: 1; color: "black" }
                    }
                }
                MouseArea {
                    anchors.fill: parent
                    onPressed: m => panel.choose(parent.colorAt(m.x, m.y))
                    onPositionChanged: m => panel.choose(parent.colorAt(m.x, m.y))
                }
            }
        }

        // ---- Pencils
        Item {
            anchors.fill: parent
            visible: panel.mode === 4
            readonly property var pencils: [
                ["Cantaloupe", "#ffcc66"], ["Honeydew", "#ccff66"], ["Spindrift", "#66ffcc"], ["Sky", "#66ccff"],
                ["Lavender", "#cc66ff"], ["Carnation", "#ff6fcf"], ["Licorice", "#000000"], ["Snow", "#ffffff"],
                ["Salmon", "#ff6666"], ["Banana", "#ffff66"], ["Flora", "#66ff66"], ["Ice", "#66ffff"],
                ["Orchid", "#6666ff"], ["Bubblegum", "#ff66ff"], ["Lead", "#191919"], ["Mercury", "#e6e6e6"],
                ["Tangerine", "#ff8000"], ["Lime", "#80ff00"], ["Sea Foam", "#00ff80"], ["Aqua", "#0080ff"],
                ["Grape", "#8000ff"], ["Strawberry", "#ff0080"], ["Tungsten", "#333333"], ["Silver", "#cccccc"],
                ["Maraschino", "#ff0000"], ["Lemon", "#ffff00"], ["Spring", "#00ff00"], ["Turquoise", "#00ffff"],
                ["Blueberry", "#0000ff"], ["Magenta", "#ff00ff"], ["Iron", "#4c4c4c"], ["Magnesium", "#b3b3b3"],
                ["Mocha", "#804000"], ["Fern", "#408000"], ["Moss", "#008040"], ["Ocean", "#004080"],
                ["Eggplant", "#400080"], ["Maroon", "#800040"], ["Steel", "#666666"], ["Aluminum", "#999999"],
                ["Cayenne", "#800000"], ["Asparagus", "#808000"], ["Clover", "#008000"], ["Teal", "#008080"],
                ["Midnight", "#000080"], ["Plum", "#800080"], ["Tin", "#7f7f7f"], ["Nickel", "#808080"]]
            readonly property int picked: pencils.findIndex(p => p[1] === panel.hex(panel.currentColor))
            QQC2.Label {
                id: pencilName
                anchors.horizontalCenter: parent.horizontalCenter
                text: parent.picked >= 0 ? parent.pencils[parent.picked][0] : " "
                font.pixelSize: 13
            }
            Grid {
                id: pencilGrid
                anchors.top: pencilName.bottom; anchors.topMargin: 6
                anchors.horizontalCenter: parent.horizontalCenter
                columns: 8
                rowSpacing: 4
                spacing: 3
                readonly property real pw: (body.width - 32 - 7 * 3) / 8
                readonly property real ph: Math.min(56, (body.height - pencilName.height - 14 - 5 * 4) / 6)
                Repeater {
                    model: parent.parent.pencils
                    Item {
                        required property var modelData
                        required property int index
                        width: pencilGrid.pw; height: pencilGrid.ph
                        readonly property bool sel: index === pencilGrid.parent.picked
                        Canvas {
                            width: parent.width; height: parent.height
                            y: parent.sel ? -4 : 0
                            property color lead: modelData[1]
                            onPaint: {
                                const c = getContext("2d");
                                c.reset();
                                const w = width, h = height, cone = h * 0.32;
                                // wood cone with the lead at its tip, then the painted body
                                c.fillStyle = "#e8c89c";
                                c.beginPath(); c.moveTo(1, cone); c.lineTo(w / 2, 0); c.lineTo(w - 1, cone); c.closePath(); c.fill();
                                c.fillStyle = lead;
                                c.beginPath(); c.moveTo(w / 2 - (w - 2) * 0.18, cone * 0.36); c.lineTo(w / 2, 0); c.lineTo(w / 2 + (w - 2) * 0.18, cone * 0.36); c.closePath(); c.fill();
                                c.fillRect(1, cone, w - 2, h - cone);
                                c.fillStyle = Qt.rgba(1, 1, 1, 0.22);
                                c.fillRect(1, cone, (w - 2) * 0.3, h - cone);
                                c.fillStyle = Qt.rgba(0, 0, 0, 0.14);
                                c.fillRect(1 + (w - 2) * 0.72, cone, (w - 2) * 0.28, h - cone);
                            }
                        }
                        MouseArea { anchors.fill: parent; onClicked: panel.choose(Qt.color(modelData[1])) }
                    }
                }
            }
        }
    }

    function toCmyk(c) {
        const k = 1 - Math.max(c.r, c.g, c.b);
        if (k >= 1) return [0, 0, 0, 1];
        return [(1 - c.r - k) / (1 - k), (1 - c.g - k) / (1 - k), (1 - c.b - k) / (1 - k), k];
    }
    function fromCmyk(m) {
        return Qt.rgba((1 - m[0]) * (1 - m[3]), (1 - m[1]) * (1 - m[3]), (1 - m[2]) * (1 - m[3]), 1);
    }

    // A slider whose track shows the colours it runs through.
    component GradientSlider: QQC2.Slider {
        id: gs
        property color colorFrom: "black"
        property color colorTo: "white"
        property bool hueTrack: false
        signal changedTo(real v)
        implicitHeight: 18
        padding: 0
        onMoved: gs.changedTo(gs.position)
        background: Rectangle {
            y: (gs.height - height) / 2
            width: gs.width; height: 8; radius: 4
            border.width: 0.5; border.color: Qt.rgba(0, 0, 0, 0.25)
            gradient: Gradient {
                orientation: Gradient.Horizontal
                GradientStop { position: 0; color: gs.hueTrack ? "#ff0000" : gs.colorFrom }
                GradientStop { position: 0.1667; color: gs.hueTrack ? "#ffff00" : Qt.tint(gs.colorFrom, Qt.rgba(gs.colorTo.r, gs.colorTo.g, gs.colorTo.b, 0.1667)) }
                GradientStop { position: 0.3333; color: gs.hueTrack ? "#00ff00" : Qt.tint(gs.colorFrom, Qt.rgba(gs.colorTo.r, gs.colorTo.g, gs.colorTo.b, 0.3333)) }
                GradientStop { position: 0.5; color: gs.hueTrack ? "#00ffff" : Qt.tint(gs.colorFrom, Qt.rgba(gs.colorTo.r, gs.colorTo.g, gs.colorTo.b, 0.5)) }
                GradientStop { position: 0.6667; color: gs.hueTrack ? "#0000ff" : Qt.tint(gs.colorFrom, Qt.rgba(gs.colorTo.r, gs.colorTo.g, gs.colorTo.b, 0.6667)) }
                GradientStop { position: 0.8333; color: gs.hueTrack ? "#ff00ff" : Qt.tint(gs.colorFrom, Qt.rgba(gs.colorTo.r, gs.colorTo.g, gs.colorTo.b, 0.8333)) }
                GradientStop { position: 1; color: gs.hueTrack ? "#ff0000" : gs.colorTo }
            }
        }
        handle: Rectangle {
            x: gs.visualPosition * (gs.width - width)
            y: (gs.height - height) / 2
            width: 14; height: 14; radius: 7
            color: "white"
            border.width: 0.5; border.color: Qt.rgba(0, 0, 0, 0.3)
        }
    }

    // ---- current colour, eyedropper, saved swatches
    Item {
        id: bottomBar
        anchors.left: parent.left; anchors.right: parent.right
        anchors.bottom: parent.bottom
        height: 48
        Rectangle { width: parent.width; height: 1; color: panel.hairline }
        Rectangle {
            id: current
            x: 15; anchors.verticalCenter: parent.verticalCenter; anchors.verticalCenterOffset: 1
            width: 30; height: 28; radius: 4
            color: panel.currentColor
            border.width: 0.5; border.color: Qt.rgba(0.5, 0.5, 0.5, 0.5)
            // drag the colour into a swatch box, as on macOS (or click a box)
            Drag.active: dragArea.drag.active
            Drag.hotSpot.x: 15; Drag.hotSpot.y: 14
            Drag.keys: ["mangoos-color"]
            MouseArea {
                id: dragArea
                anchors.fill: parent
                drag.target: dragGhost
                onReleased: { dragGhost.Drag.drop(); dragGhost.x = 0; dragGhost.y = 0; }
            }
            Rectangle {
                id: dragGhost
                width: 14; height: 14; radius: 2
                color: panel.currentColor
                visible: dragArea.drag.active
                Drag.active: dragArea.drag.active
                Drag.keys: ["mangoos-color"]
                Drag.hotSpot.x: 7; Drag.hotSpot.y: 7
            }
        }
        // the eyedropper: any colour on the screen (the desktop portal's picker)
        Kirigami.Icon {
            id: dropper
            x: current.x + current.width + 8
            anchors.verticalCenter: current.verticalCenter
            width: 16; height: 16
            source: "color-picker-symbolic"
            color: panel.ink
            isMask: true
            MouseArea {
                anchors.fill: parent; anchors.margins: -3
                onClicked: panel.host.runAsync("sh", ["-c", "PATH=\"$HOME/.local/bin:$PATH\"; exec \"$(command -v mangoos-pointer || echo /usr/libexec/mangoos-pointer)\" pick-color"], (code, out) => {
                    const c = String(out || "").trim();
                    if (code === 0 && /^#[0-9a-f]{6}$/i.test(c)) panel.choose(Qt.color(c));
                })
            }
        }
        Grid {
            anchors.right: parent.right; anchors.rightMargin: 15
            anchors.verticalCenter: current.verticalCenter
            columns: 10
            spacing: 1
            Repeater {
                model: 20
                DropArea {
                    required property int index
                    width: 13; height: 13
                    keys: ["mangoos-color"]
                    onDropped: panel.saveSwatch(index, panel.hex(panel.currentColor))
                    Rectangle {
                        anchors.fill: parent
                        color: panel.swatches[index] || "transparent"
                        border.width: parent.containsDrag ? 1.5 : 0.75
                        border.color: parent.containsDrag ? Kirigami.Theme.highlightColor
                                                          : (panel.dark ? Qt.rgba(1, 1, 1, 0.25) : Qt.rgba(0, 0, 0, 0.2))
                    }
                    MouseArea {
                        anchors.fill: parent
                        onClicked: if (panel.swatches[index]) panel.choose(Qt.color(panel.swatches[index]))
                    }
                }
            }
        }
    }
}
