// SPDX-License-Identifier: GPL-3.0-or-later
// MangoOS: macOS 27's traffic lights for touch (2026-12-30). A finger on a
// window's traffic lights brings up larger ones, with their symbols, on a
// capsule of the same glass as About This Mac's. Measured frame by frame from
// 1080p hands-on video of the touchscreen MacBook Pro (lights 67 px across,
// 88 px apart, capsule 104 px tall, symbols about a third of a light across
// with thin strokes): they grow out to the left of the green one in 0.15 s;
// the one under a finger swells to twice its size over 0.3 s and is pulled
// towards it, and springs back in 0.25 s; 0.55 s after the finger lifts they
// shrink back in 0.3 s. The green-button KWin plugin
// (effects/mangoos-greenbutton) says where, takes the touches and does what
// is tapped; this only draws, and takes no input.
import QtQuick
import QtQuick.Window
import org.kde.layershell as LayerShell
import org.kde.mac.tahoe.launcher as NativeGlass

Window {
    id: win
    title: "mangoos-touch-lights"
    color: "transparent"
    visible: false
    flags: Qt.FramelessWindowHint | Qt.WindowTransparentForInput
    LayerShell.Window.scope: "mangoos-touch-lights"
    LayerShell.Window.layer: LayerShell.Window.LayerOverlay
    LayerShell.Window.anchors: LayerShell.Window.AnchorTop | LayerShell.Window.AnchorBottom
                               | LayerShell.Window.AnchorLeft | LayerShell.Window.AnchorRight
    LayerShell.Window.exclusionZone: -1
    LayerShell.Window.keyboardInteractivity: LayerShell.Window.KeyboardInteractivityNone

    // ---- measured (points), from the lights at rest: 23 apart ----
    readonly property real restGap: 23
    readonly property real restBody: 13.6     // the theme's light, in its 16 pt square
    readonly property real gap: 42            // 23 x 88/48.5
    readonly property real body: 32           // 0.76 of the gap
    readonly property real pad: 9             // capsule 1.55 lights tall
    readonly property real pressScale: 2
    readonly property real pull: 0.4          // of the finger's offset from the light
    readonly property real maxPull: 16
    // The theme draws each light in a square, its body 6.8 of 8 across.
    readonly property real bodyInSquare: 13.6 / 16

    property int pressed: -1
    property real pressDx: 0
    property real pressDy: 0

    // The green light's centre on this screen, and the theme's pictures.
    property real greenX: 0
    property real greenY: 0
    property string themeDir: ""
    property bool shown: false

    // 0 at rest, 1 open.
    property real grow: shown ? 1 : 0
    Behavior on grow {
        NumberAnimation {
            duration: win.shown ? 150 : 300
            easing.type: win.shown ? Easing.OutCubic : Easing.InOutSine
        }
    }
    onGrowChanged: if (grow === 0 && !shown) visible = false

    readonly property real curGap: restGap + (gap - restGap) * grow
    readonly property real curBody: restBody + (body - restBody) * grow
    readonly property real curPad: pad * grow
    readonly property real capH: curBody + 2 * curPad
    readonly property real capW: 2 * curGap + capH
    readonly property real capX: greenX + capH / 2 - capW
    readonly property real capY: greenY - capH / 2

    function screenNamed(name) {
        for (const s of Qt.application.screens)
            if (s.name === name) return s;
        return Qt.application.screens[0];
    }

    // The glass, as About This Mac asks for it: the "about" blur.
    NativeGlass.GlassSettings { component: "about"; window: win }
    NativeGlass.ControlGlass {
        window: win
        maskWindow: false
        surfaces: win.visible && win.grow > 0
                  ? [{ x: Math.round(win.capX), y: Math.round(win.capY), width: Math.round(win.capW),
                       height: Math.round(win.capH), radius: Math.round(win.capH) / 2 }]
                  : []
    }

    Connections {
        target: menu
        function onLightsShown(data) {
            win.screen = win.screenNamed(data.output);
            win.greenX = data.x - win.screen.virtualX;
            win.greenY = data.y - win.screen.virtualY;
            win.themeDir = data.theme || "";
            win.pressed = -1;
            win.visible = true;
            win.shown = true;
        }
        function onLightsHidden() { win.shown = false; win.pressed = -1; }
        function onLightPressed(data) {
            win.pressDx = data.dx;
            win.pressDy = data.dy;
            win.pressed = data.index;
        }
        function onLightReleased() { win.pressed = -1; }
    }

    // The glass's tint, a mid grey (measured against both the window under
    // it and the wallpaper), with a light rim.
    Rectangle {
        x: win.capX
        y: win.capY
        width: win.capW
        height: win.capH
        radius: height / 2
        opacity: Math.min(1, win.grow * 1.5)
        color: Qt.rgba(0.68, 0.68, 0.69, 0.78)
        border.width: 1
        border.color: Qt.rgba(1, 1, 1, 0.5)
        antialiasing: true
    }

    Repeater {
        model: ["close", "minimize", "maximize"]
        delegate: Item {
            id: light
            required property string modelData
            required property int index
            readonly property bool down: win.pressed === index
            property real swell: down ? 1 : 0
            Behavior on swell {
                NumberAnimation { duration: light.down ? 300 : 250; easing.type: Easing.OutCubic }
            }
            function pulled(d) {
                return Math.max(-win.maxPull, Math.min(win.maxPull, d * win.pull));
            }
            readonly property real size: win.curBody * (1 + (win.pressScale - 1) * swell)
            x: win.greenX - (2 - index) * win.curGap - size / 2 + swell * pulled(win.pressDx)
            y: win.greenY - size / 2 + swell * pulled(win.pressDy)
            width: size
            height: size
            z: down ? 1 : 0

            // The theme's light (its first square: active, no symbol).
            Item {
                anchors.centerIn: parent
                width: light.size / win.bodyInSquare
                height: width
                clip: true
                Image {
                    width: parent.width
                    height: parent.width * 8
                    source: win.themeDir ? "file://" + win.themeDir + light.modelData + ".svg" : ""
                    sourceSize: Qt.size(160, 1280)
                    smooth: true
                    mipmap: true
                }
            }

            // The symbol, thin as macOS 27 draws it on the larger lights,
            // in the theme's colours.
            Canvas {
                id: glyph
                // It keeps its size when the light swells under a finger.
                anchors.centerIn: parent
                width: win.curBody
                height: win.curBody
                opacity: Math.min(1, win.grow * 1.5)
                antialiasing: true
                onWidthChanged: requestPaint()
                onPaint: {
                    const g = getContext("2d");
                    const d = width, c = d / 2;
                    g.reset();
                    g.lineCap = "round";
                    if (light.index === 0) {
                        const h = 0.15 * d;
                        g.strokeStyle = "#921b1b";
                        g.lineWidth = 0.08 * d;
                        g.beginPath();
                        g.moveTo(c - h, c - h); g.lineTo(c + h, c + h);
                        g.moveTo(c + h, c - h); g.lineTo(c - h, c + h);
                        g.stroke();
                    } else if (light.index === 1) {
                        const h = 0.16 * d;
                        g.strokeStyle = "#8b5006";
                        g.lineWidth = 0.07 * d;
                        g.beginPath();
                        g.moveTo(c - h, c); g.lineTo(c + h, c);
                        g.stroke();
                    } else {
                        // Two arrowheads, corner to corner, 0.3 of the light.
                        const s = 0.30 * d, a = c - s / 2, b = c + s / 2, l = s * 0.72;
                        g.fillStyle = "#287f10";
                        g.beginPath();
                        g.moveTo(a, a); g.lineTo(a + l, a); g.lineTo(a, a + l); g.closePath();
                        g.moveTo(b, b); g.lineTo(b - l, b); g.lineTo(b, b - l); g.closePath();
                        g.fill();
                    }
                }
            }
        }
    }
}
