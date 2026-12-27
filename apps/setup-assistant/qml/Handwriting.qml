// SPDX-License-Identifier: GPL-3.0-or-later
// A handwritten word as a glass tube (hello, welcome...), drawn stroke by
// stroke as `written` goes from 0 to 1. The words are in Lettering.js.
// Glass as Tahoe's (shaders/tubeglass.frag).
import QtQuick
import QtQuick.Effects
import QtQuick.Shapes
import "Lettering.js" as Lettering

Item {
    id: hand
    property string word: "hello"
    property real written: 1
    property real thickness: 15.5
    readonly property var glyphs: Lettering.words[word]
    readonly property real baselineY: glyphs.baseline
    readonly property real total: glyphs.strokes.reduce((sum, s) => sum + s.length, 0)
    // How long writing it takes at macOS's pen speed (its hello, measured in
    // the video: about 1.5 s, at a steady pace).
    readonly property int writingTime: 1500 * total / Lettering.words.hello.strokes.reduce((sum, s) => sum + s.length, 0)
    width: glyphs.width
    height: glyphs.height

    // How far along the word each stroke starts.
    readonly property var starts: {
        let at = 0;
        return glyphs.strokes.map(s => { const here = at; at += s.length; return here; });
    }

    // Every stroke of the word in one colour and width, written so far.
    component Strokes: Item {
        id: strokes
        property color color: "white"
        property real lineWidth: hand.thickness
        property real dx: 0
        property real dy: 0
        anchors.fill: parent
        Repeater {
            model: hand.glyphs.strokes
            Shape {
                id: stroke
                required property var modelData
                required property int index
                // Bound to `written` directly, so it follows the animation.
                readonly property real progress: Math.max(0, Math.min(1, (hand.written * hand.total - hand.starts[index]) / modelData.length))
                anchors.fill: parent
                x: strokes.dx; y: strokes.dy
                // Opacity, not visible: items shown later inside the hidden glass
                // layer never reach the screen.
                opacity: progress > 0 ? 1 : 0
                ShapePath {
                    strokeColor: strokes.color
                    strokeWidth: strokes.lineWidth
                    fillColor: "transparent"
                    capStyle: ShapePath.RoundCap
                    joinStyle: ShapePath.RoundJoin
                    trim.start: 0
                    trim.end: stroke.progress
                    PathSvg { path: stroke.modelData.d }
                }
            }
        }
    }

    // The glass, as Tahoe's (the Control Centre's material): the wallpaper
    // behind the word, blurred, refracted through the tube's convex rim, with
    // its RGB drift and rim highlight. See shaders/tubeglass.frag.
    property Item backdrop: typeof win !== "undefined" ? win.backdrop : null
    readonly property real pad: 24

    // The strokes, sharp: the tube's outline.
    Strokes { id: shape; visible: false; layer.enabled: true; layer.samples: 4; color: "white" }
    // Its depth, from the edge to the middle: eight nested copies of the
    // strokes, each narrower and a quarter opaque, so the opacity they stack
    // up to says how far in a point is (the shader undoes it), then softened.
    Item {
        id: levels
        anchors.fill: parent
        visible: false
        layer.enabled: true
        layer.samples: 4
        Repeater {
            model: 8
            Strokes {
                required property int index
                color: Qt.rgba(1, 1, 1, 0.25)
                lineWidth: hand.thickness * (1 - index / 8)
            }
        }
    }
    MultiEffect {
        id: depth
        anchors.fill: parent
        source: levels
        visible: false
        layer.enabled: true
        autoPaddingEnabled: false
        blurEnabled: true
        blurMax: 3
        blur: 1
    }
    // The wallpaper behind the word (and a little around it, for the lens to
    // reach), blurred as the Control Centre's glass (BlurStrength 7.17).
    ShaderEffectSource {
        id: behind
        width: hand.width + 2 * hand.pad
        height: hand.height + 2 * hand.pad
        visible: false
        sourceItem: hand.backdrop
        live: true
        sourceRect: {
            hand.x; hand.y; hand.width;   // follow the word
            if (!hand.backdrop) return Qt.rect(0, 0, 0, 0);
            const p = hand.mapToItem(hand.backdrop, -hand.pad, -hand.pad);
            return Qt.rect(p.x, p.y, width, height);
        }
    }
    MultiEffect {
        id: behindBlurred
        width: behind.width; height: behind.height
        source: behind
        visible: false
        layer.enabled: true
        autoPaddingEnabled: false
        blurEnabled: true
        blurMax: 8
        blur: 0.9
    }
    ShaderEffect {
        id: glass
        anchors.fill: parent
        visible: hand.backdrop !== null
        property var maskSource: shape
        property var heightSource: depth
        property var backdrop: behindBlurred
        property size size: Qt.size(width, height)
        property size pad: Qt.size(hand.pad, hand.pad)
        property real halfWidth: hand.thickness / 2
        // The Control Centre's material (kwinrc [Effect-liquidglass],
        // "control-center"), lit as a tube to match macOS's hello: a
        // brighter, wider rim and its surroundings reflected.
        property real refractionWidth: 10.6
        property real edgeLensDepth: 55
        property real rgbDriftStrength: 0.27
        property real highlightWidth: 3.5
        property real highlightStrength: 0.85
        property real brightness: 0.97
        property real surface: 0.3
        property real lensReach: 4
        fragmentShader: "qrc:/shaders/tubeglass.frag.qsb"
        layer.enabled: true
        layer.effect: MultiEffect {
            shadowEnabled: true
            shadowColor: Qt.rgba(0, 0.05, 0.12, 0.35)
            shadowBlur: 0.3
            shadowVerticalOffset: 2
        }
    }
}
