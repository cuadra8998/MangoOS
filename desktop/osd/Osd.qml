/*
    SPDX-FileCopyrightText: 2026 MangoOS contributors
    SPDX-License-Identifier: GPL-2.0-or-later

    MangoOS: macOS 26's volume and brightness HUD, in place of Plasma's
    on-screen display (plasmashell loads this file as the Osd type of
    org.kde.plasma.workspace.osd; build/osd-hud.py installs it).

    Measured frame by frame on macOS 26 (in points; MangoOS's menu bar is
    30 px, as macOS 26's is 30 pt in the reference):
    - a 269 x 59 glass pill, 23.6 pt corners, 7 pt under the menu bar and
      42 pt from the right edge of the screen (overlaid on the reference);
    - the title (output device or display) in 12 pt semibold white at
      x 16, baseline 21.4;
    - a 5.6 pt level bar from x 32.3 to the width - 32.3, centred at
      y 38.4, white on a darker track, with 17 dots (2 pt, the 16 steps)
      under it at y 46.9;
    - SF Symbols at both ends (speaker / speaker with three waves, the
      small and the large sun), sized and placed as measured;
    - a change of level slides the bar (ease out, 0.4 s); switching between
      volume and brightness cross-fades the title and the symbols in
      0.15 s while the bar jumps to the new level;
    - it stays 1.1 s after the last change. Opening and closing (fade,
      0.93 -> 1 scale, a 5 pt drop) is KWin's mangoos_hud effect, so the
      glass fades with it.
*/

import QtQuick
import org.kde.kirigami as Kirigami
import org.kde.layershell as LayerShell
import org.kde.plasma.private.volume as PlasmaPa
import org.kde.mac.tahoe.launcher as Tahoe

Window {
    id: hud

    // What plasmashell's Osd sets (shell/osd.cpp).
    property int timeout: 1100
    property var osdValue
    property int osdMaxValue: 100
    property string osdAdditionalText: ""
    property string icon
    property bool showingProgress: false

    // ---- Geometry, in points (logical px) ----
    readonly property real hudWidth: 269
    readonly property real hudHeight: 59
    // Fitted to the edge profile; a whole number, as KWin's rounded glass needs.
    readonly property real cornerRadius: 22
    readonly property real trackInset: 32.3
    readonly property real trackY: 38.4
    readonly property real trackThickness: 5.6
    readonly property real dotsY: 46.9
    readonly property real dotSize: 2.1
    readonly property int dotCount: 17
    readonly property real titleX: 14.7
    readonly property real titleBaseline: 20.9
    // Tahoe's glass draws a rounded region 1 pt inside its edge (and its
    // radius 1 pt smaller): the window and its glass surface are 1 pt larger
    // all round, so the glass seen is exactly the HUD's size and radius.
    readonly property real glassInset: 1

    readonly property string symbols: "file:///usr/share/plasma/plasmoids/org.kde.mac-tahoe-liquid-kde.controlcenter/contents/ui/symbols/mttkde-control-"

    // ---- What is shown (set together by sync()) ----
    property string kind: ""          // volume, brightness, keyboard, microphone, media, text
    property real level: 0            // 0..1
    property bool levelAnimated: false
    property int activeFace: 0

    title: "mangoos-hud"
    color: "transparent"
    flags: Qt.FramelessWindowHint | Qt.WindowDoesNotAcceptFocus | Qt.WindowTransparentForInput
    width: hudWidth + 2 * glassInset
    height: hudHeight + 2 * glassInset

    LayerShell.Window.scope: "on-screen-display"
    LayerShell.Window.layer: LayerShell.Window.LayerOverlay
    LayerShell.Window.anchors: LayerShell.Window.AnchorTop | LayerShell.Window.AnchorRight
    LayerShell.Window.keyboardInteractivity: LayerShell.Window.KeyboardInteractivityNone
    LayerShell.Window.exclusionZone: -1
    LayerShell.Window.activateOnShow: false
    LayerShell.Window.wantsToBeOnActiveScreen: true
    // 30 pt menu bar + 7 pt gap; 42 pt from the right edge (overlaid on
    // macOS 26's HUD; layer-shell margins take whole points).
    Component.onCompleted: LayerShell.Window.margins = {left: 0, top: 37 - glassInset, right: 42 - glassInset, bottom: 0}

    // Tahoe's Liquid Glass behind the pill (KWin's liquidglass effect).
    property Tahoe.ControlGlass glass: Tahoe.ControlGlass {
        window: hud
        surfaces: [{x: 0, y: 0, width: hud.width, height: hud.height, radius: hud.cornerRadius + hud.glassInset}]
    }

    function kindFor(iconName, progress) {
        if (iconName.startsWith("audio-volume")) return "volume";
        if (iconName === "video-display-brightness") return progress ? "brightness" : "text";
        if (iconName === "input-keyboard-brightness") return "keyboard";
        if (iconName.startsWith("microphone-sensitivity")) return "microphone";
        return progress ? "media" : "text";
    }

    function displayName() {
        const s = hud.screen;
        if (!s || /^(eDP|LVDS|DSI)/.test(s.name)) return i18n("Built-in Display");
        const name = [s.manufacturer, s.model].filter(x => x && x.length).join(" ");
        return name.length ? name : s.name;
    }

    // macOS names the output as people know it ("MacBook Pro Speakers",
    // "External Headphones", the AirPods' name), not by its sound card.
    function outputName(sink) {
        if (!sink) return i18n("Built-in Speakers");
        const port = sink.ports && sink.ports.length ? sink.ports[sink.activePortIndex] : null;
        const portName = port ? String(port.name) + " " + String(port.description) : "";
        if (/bluez/i.test(sink.name) || /usb/i.test(sink.name)) return sink.description;
        if (/headphone|headset/i.test(portName)) return i18n("External Headphones");
        if (/speaker/i.test(portName) || /speaker/i.test(sink.name)) return i18n("Built-in Speakers");
        if (/hdmi|displayport/i.test(portName) && port.description) return port.description;
        return sink.description || i18n("Built-in Speakers");
    }

    // The microphone the same way (macOS has no HUD for it; Plasma does).
    function inputName(source) {
        if (!source) return i18n("Built-in Microphone");
        const port = source.ports && source.ports.length ? source.ports[source.activePortIndex] : null;
        const portName = port ? String(port.name) + " " + String(port.description) : "";
        if (/bluez/i.test(source.name) || /usb/i.test(source.name)) return source.description;
        if (/headset|headphone|line/i.test(portName)) return i18n("External Microphone");
        if (/mic/i.test(portName) || /mic/i.test(source.name)) return i18n("Built-in Microphone");
        return source.description || i18n("Built-in Microphone");
    }

    function titleFor(k) {
        if (osdAdditionalText.length && k !== "volume") return osdAdditionalText;
        switch (k) {
        case "volume": return outputName(PlasmaPa.PreferredDevice.sink);
        case "microphone": return inputName(PlasmaPa.PreferredDevice.source);
        case "brightness": return displayName();
        case "keyboard": return i18n("Keyboard Brightness");
        default: return String(osdValue ?? "");
        }
    }

    // [left symbol, right symbol]: an SF Symbol (Tahoe's) or a themed icon.
    function symbolsFor(k) {
        const muted = icon === "audio-volume-muted";
        switch (k) {
        case "volume": return ["speaker-low", muted ? "speaker-off" : "speaker"];
        case "brightness":
        case "keyboard": return ["sun-low", "sun"];
        default: return ["", ""];
        }
    }

    function sync() {
        const k = kindFor(icon, showingProgress);
        const muted = icon === "audio-volume-muted";
        const max = osdMaxValue > 0 ? osdMaxValue : 100;
        const value = (showingProgress && !muted) ? Math.max(0, Math.min(1, Number(osdValue) / max)) : 0;
        const t = titleFor(k);
        const syms = symbolsFor(k);
        const face = activeFace === 0 ? faceA : faceB;
        const changed = k !== kind || t !== face.title || syms[0] !== face.leftSymbol || syms[1] !== face.rightSymbol;

        if (!visible || !changed) {
            // Same HUD: the bar slides to the new level (ease out, 0.4 s).
            levelAnimated = visible && k === kind;
            level = value;
            face.setFace(t, syms[0], syms[1], syms[1] ? "" : icon, k === "text");
            if (!visible) {
                faceSwap.stop();
                face.opacity = 1;
                (activeFace === 0 ? faceB : faceA).opacity = 0;
            }
        } else {
            // Volume <-> brightness: cross-fade the title and symbols, the
            // bar jumps.
            levelAnimated = false;
            level = value;
            const next = activeFace === 0 ? faceB : faceA;
            next.setFace(t, syms[0], syms[1], syms[1] ? "" : icon, k === "text");
            faceSwap.stop();
            fadeIn.target = next;
            fadeOut.target = face;
            activeFace = 1 - activeFace;
            faceSwap.start();
        }
        kind = k;
    }

    onOsdValueChanged: Qt.callLater(sync)
    onOsdMaxValueChanged: Qt.callLater(sync)
    onOsdAdditionalTextChanged: Qt.callLater(sync)
    onIconChanged: Qt.callLater(sync)
    onShowingProgressChanged: Qt.callLater(sync)
    onVisibleChanged: if (visible) sync()

    ParallelAnimation {
        id: faceSwap
        NumberAnimation { id: fadeIn; property: "opacity"; from: 0; to: 1; duration: 150; easing.type: Easing.Linear }
        NumberAnimation { id: fadeOut; property: "opacity"; to: 0; duration: 150; easing.type: Easing.Linear }
    }

    Item {
        id: content
        x: hud.glassInset
        y: hud.glassInset
        width: hud.hudWidth
        height: hud.hudHeight

        // The level bar: track, white fill, and the 16 steps under it.
        Rectangle {
            id: track
            x: hud.trackInset
            width: hud.hudWidth - 2 * hud.trackInset
            height: hud.trackThickness
            y: hud.trackY - height / 2
            radius: height / 2
            // macOS darkens the glass here (a plus-darker blend, which a
            // window can't do); this black is the closest plain blend.
            color: Qt.rgba(0, 0, 0, 0.26)
            visible: hud.kind !== "text"

            Rectangle {
                id: fill
                height: parent.height
                radius: parent.radius
                color: "white"
                width: hud.level > 0 ? Math.max(height, parent.width * hud.level) : 0
                Behavior on width {
                    enabled: hud.levelAnimated
                    NumberAnimation { duration: 400; easing.type: Easing.OutQuad }
                }
            }
        }

        Item {
            anchors.fill: parent
            layer.enabled: true
            layer.effect: Vibrant { tone: hud.symbolTone }
            Repeater {
                model: hud.kind !== "text" ? hud.dotCount : 0
                Rectangle {
                    readonly property real inset: 1.4
                    width: hud.dotSize
                    height: hud.dotSize
                    radius: width / 2
                    color: "white"
                    x: track.x + inset + index * (track.width - 2 * inset) / (hud.dotCount - 1) - width / 2
                    y: hud.dotsY - height / 2
                }
            }
        }

        HudFace { id: faceA; anchors.fill: parent; opacity: 1 }
        HudFace { id: faceB; anchors.fill: parent; opacity: 0 }
    }

    component HudFace: Item {
        id: face
        property string title
        property string leftSymbol
        property string rightSymbol
        property string themedIcon
        property bool textOnly       // no level: title and icon centred

        function setFace(t, l, r, themed, onlyText) {
            title = t;
            leftSymbol = l;
            rightSymbol = r;
            themedIcon = themed;
            textOnly = onlyText;
        }

        Text {
            id: titleText
            x: hud.titleX
            y: face.textOnly ? (hud.hudHeight - height) / 2 : hud.titleBaseline - baselineOffset
            width: hud.hudWidth - hud.titleX - (face.textOnly && face.themedIcon.length ? 40 : 16)
            text: face.title
            color: "white"
            layer.enabled: true
            layer.effect: Vibrant { tone: hud.titleTone }
            font.family: "SF Pro Text"
            // Measured: the title is 176 pt wide and 10.3 pt from cap top to
            // descender; with MangoOS's free SF stand-in that is 11.1 px
            // (pixelSize takes whole pixels: 11.1 px = 8.325 pt at 96 dpi).
            font.pointSize: 8.325
            font.weight: Font.DemiBold
            elide: Text.ElideRight
            renderType: Text.QtRendering
        }

        // SF Symbols, sized by their measured glyph boxes (each SVG's glyph is
        // centred in its 24-unit box; values are the glyph's points).
        Symbol {
            name: face.leftSymbol
            glyph: face.leftSymbol === "speaker-low" ? Qt.size(6.5, 9.6)
                 : face.leftSymbol === "sun-low" ? Qt.size(10.8, 10.8) : Qt.size(0, 0)
            box: face.leftSymbol === "speaker-low" ? Qt.size(14.9, 22) : Qt.size(22, 22)
            centerX: face.leftSymbol === "speaker-low" ? 15.2 + glyph.width / 2 : 14.2 + glyph.width / 2
            centerY: 38.65
        }
        Symbol {
            name: face.rightSymbol
            glyph: face.rightSymbol === "speaker" ? Qt.size(14.6, 10.4)
                 : face.rightSymbol === "speaker-off" ? Qt.size(11, 11)
                 : face.rightSymbol === "sun" ? Qt.size(12.0, 12.0) : Qt.size(0, 0)
            box: face.rightSymbol === "speaker" ? Qt.size(24, 17.05)
               : face.rightSymbol === "sun" ? Qt.size(21.9, 22) : Qt.size(22, 22)
            centerX: hud.hudWidth - (face.rightSymbol === "sun" ? 14.2 : 15.1) - glyph.width / 2
            centerY: face.rightSymbol === "sun" ? 38.9 : 38.65
        }

        // What macOS has no HUD for (keyboard layout, the microphone, a
        // player's volume...): Plasma's icon, symbolic, at the right of the
        // title, or at the end of the level as the speaker would be.
        Kirigami.Icon {
            visible: face.themedIcon.length > 0
            source: face.themedIcon.length && !face.themedIcon.endsWith("-symbolic")
                ? face.themedIcon + "-symbolic" : face.themedIcon
            width: face.textOnly ? 16 : 14
            height: width
            x: face.textOnly ? hud.hudWidth - 16 - width : hud.hudWidth - 15.1 - 14.6 / 2 - width / 2
            y: face.textOnly ? (hud.hudHeight - height) / 2 : 38.65 - height / 2
            isMask: true
            color: "white"
            layer.enabled: true
            layer.effect: Vibrant { tone: hud.symbolTone }
        }
    }

    component Symbol: Kirigami.Icon {
        property string name
        property size glyph      // glyph size wanted, in points
        property size box        // glyph size inside the SVG's 24-unit box
        property real centerX
        property real centerY
        visible: name.length > 0
        source: name.length ? hud.symbols + name + ".svg" : ""
        readonly property real unit: box.height > 0 ? glyph.height / box.height : 0
        width: 24 * unit
        height: 24 * unit
        x: centerX - width / 2
        y: centerY - height / 2
        isMask: true
        color: "white"
        smooth: true
        layer.enabled: true
        layer.effect: Vibrant { tone: hud.symbolTone }
    }

    // Premultiplied colours, measured: macOS draws the symbols and dots as
    // the glass + 50% grey (plus-lighter vibrancy) and the title as 76% white
    // over the glass + 13% grey. Light with no opacity is lost in KWin's
    // colour conversion (it shows in screenshots, not on the screen), so the
    // symbols and dots are drawn in a marker colour that the mangoos_vibrancy
    // KWin effect turns into that added light (effects/mangoos-vibrancy);
    // without the effect the marker reads as a light lavender grey. The
    // title is ordinary white with the opacity that lands on macOS's
    // brightness over the HUD's glass.
    readonly property vector4d symbolTone: Qt.vector4d(0.60, 0.56, 0.64, 0.75)
    readonly property vector4d titleTone: Qt.vector4d(0.95, 0.95, 0.95, 0.95)

    component Vibrant: ShaderEffect {
        property vector4d tone
        fragmentShader: Qt.resolvedUrl("vibrant.frag.qsb")
    }
}
