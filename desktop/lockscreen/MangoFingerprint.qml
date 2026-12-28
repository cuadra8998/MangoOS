// SPDX-License-Identifier: GPL-3.0-or-later
// MangoOS lock screen: the finger on the reader. A small fingerprint at the
// top middle of the screen, hidden until a finger is read:
//   touch()   - a finger was there (but not read well): the ridges light up
//               from the middle outwards, and it fades again;
//   succeed() - it matched: the ridges light up, white, and it stays while
//               the lock screen goes;
//   fail()    - it didn't match: the ridges light up red, and it shakes.
// Drawn here (nested arcs, a few broken), not taken from an icon set.
import QtQuick
import QtQuick.Shapes
import Qt5Compat.GraphicalEffects

Item {
    id: glyph
    property real size: 46
    // How far the light has spread, from the middle ridge (0) to the outer (1).
    property real lit: 0
    property color tint: "white"

    width: size
    height: size
    opacity: 0
    scale: 0.8
    transform: Translate { id: shift }

    function touch() {
        tint = "white";
        failAnim.stop(); succeedAnim.stop();
        touchAnim.restart();
    }
    function succeed() {
        tint = "white";
        touchAnim.stop(); failAnim.stop();
        succeedAnim.restart();
    }
    function fail() {
        tint = "#ff6961";
        touchAnim.stop(); succeedAnim.stop();
        failAnim.restart();
    }

    readonly property var ridges: [
        // [radius (of size), start angle, sweep], angles clockwise from 3 o'clock.
        [0.07, 180, 300],
        [0.15, 165, 245],
        [0.15, 70, 55],
        [0.23, 150, 255],
        [0.31, 140, 120],
        [0.31, 285, 95],
        [0.39, 145, 250],
        [0.47, 175, 190],
    ]

    Item {
        id: art
        anchors.fill: parent
        Repeater {
            model: glyph.ridges
            Shape {
                required property var modelData
                required property int index
                anchors.fill: parent
                preferredRendererType: Shape.CurveRenderer
                // Each ridge lights as the light reaches it.
                readonly property real at: modelData[0] / 0.47
                opacity: 0.32 + 0.68 * Math.max(0, Math.min(1, (glyph.lit - at * 0.8) / 0.2 + 1))
                ShapePath {
                    strokeColor: glyph.tint
                    strokeWidth: Math.max(1.4, glyph.size * 0.055)
                    fillColor: "transparent"
                    capStyle: ShapePath.RoundCap
                    PathAngleArc {
                        centerX: glyph.size / 2
                        centerY: glyph.size * 0.56
                        radiusX: glyph.size * modelData[0] * 0.86
                        radiusY: glyph.size * modelData[0]
                        startAngle: modelData[1]
                        sweepAngle: modelData[2]
                    }
                }
            }
        }
        layer.enabled: true
        layer.effect: DropShadow { radius: 10; samples: 21; color: Qt.rgba(0, 0, 0, 0.3); verticalOffset: 1 }
    }

    SequentialAnimation {
        id: touchAnim
        ParallelAnimation {
            NumberAnimation { target: glyph; property: "opacity"; to: 1; duration: 160 }
            NumberAnimation { target: glyph; property: "scale"; to: 1; duration: 220; easing.type: Easing.OutBack }
            NumberAnimation { target: glyph; property: "lit"; from: 0; to: 1; duration: 420; easing.type: Easing.OutCubic }
        }
        PauseAnimation { duration: 700 }
        ParallelAnimation {
            NumberAnimation { target: glyph; property: "opacity"; to: 0; duration: 260 }
            NumberAnimation { target: glyph; property: "scale"; to: 0.8; duration: 260 }
        }
    }
    ParallelAnimation {
        id: succeedAnim
        NumberAnimation { target: glyph; property: "opacity"; to: 1; duration: 140 }
        NumberAnimation { target: glyph; property: "scale"; to: 1; duration: 220; easing.type: Easing.OutBack }
        NumberAnimation { target: glyph; property: "lit"; from: 0; to: 1; duration: 380; easing.type: Easing.OutCubic }
    }
    SequentialAnimation {
        id: failAnim
        ParallelAnimation {
            NumberAnimation { target: glyph; property: "opacity"; to: 1; duration: 140 }
            NumberAnimation { target: glyph; property: "scale"; to: 1; duration: 200; easing.type: Easing.OutBack }
            NumberAnimation { target: glyph; property: "lit"; from: 0; to: 1; duration: 300 }
        }
        NumberAnimation { target: shift; property: "x"; to: -7; duration: 50 }
        NumberAnimation { target: shift; property: "x"; to: 6; duration: 80 }
        NumberAnimation { target: shift; property: "x"; to: -4; duration: 70 }
        NumberAnimation { target: shift; property: "x"; to: 0; duration: 60 }
        PauseAnimation { duration: 600 }
        ParallelAnimation {
            NumberAnimation { target: glyph; property: "opacity"; to: 0; duration: 260 }
            NumberAnimation { target: glyph; property: "scale"; to: 0.8; duration: 260 }
        }
    }
}
