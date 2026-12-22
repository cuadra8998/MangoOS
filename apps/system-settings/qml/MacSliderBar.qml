// SPDX-License-Identifier: GPL-3.0-or-later
// macOS 26's slider. Measured off macOS 26 (System Settings > Accessibility >
// Display and Control Center's Display, against their 13-point labels): a
// 7.5-point track (dark: about 5% white), accent up to the knob, and a 33 × 21 white pill knob with
// a soft shadow. While it is held the knob turns into Liquid Glass: a clear
// capsule 1.3 times its size (43 × 28) with a one-point lit rim (sky blue
// along the top, bright on the left, dimmer grey to the right and bottom),
// a dark hairline outside it and a faint frost inside, the track showing
// through. It grows with a little spring and settles back when let go.
import QtQuick
import QtQuick.Controls as QQC2
import QtQuick.Shapes
import org.kde.kirigami as Kirigami

QQC2.Slider {
    id: sl
    readonly property bool dark: Kirigami.ColorUtils.brightnessForColor(Kirigami.Theme.backgroundColor) === Kirigami.ColorUtils.Dark
    // The knob at rest, and the glass it becomes while held.
    property real knobWidth: 33
    property real knobHeight: 21
    property real trackHeight: 7.5
    readonly property real glassWidth: Math.round(knobWidth * 1.3)
    readonly property real glassHeight: Math.round(knobHeight * 1.32)
    // 0 at rest, 1 held (springs a little past 1 on the way).
    property real held: pressed ? 1 : 0
    Behavior on held {
        NumberAnimation {
            duration: sl.pressed ? 220 : 260
            easing.type: sl.pressed ? Easing.OutBack : Easing.OutCubic
            easing.overshoot: 1.6
        }
    }

    padding: 0
    implicitWidth: 200
    implicitHeight: knobHeight + 1
    background: Rectangle {
        x: sl.leftPadding
        y: sl.topPadding + (sl.availableHeight - height) / 2
        width: sl.availableWidth; height: sl.trackHeight; radius: height / 2
        // macOS 26 dark: a faint track, about 5% white (34 on a 23 group).
        color: sl.dark ? Qt.rgba(1, 1, 1, 0.055) : Qt.rgba(0, 0, 0, 0.1)
        opacity: sl.enabled ? 1 : 0.45
        // The accent follows the value (none at the minimum: the glass
        // shows only the track there, as on macOS).
        Rectangle {
            width: sl.visualPosition * parent.width
            visible: width > 0
            height: parent.height; radius: height / 2
            color: Kirigami.Theme.highlightColor
        }
    }
    handle: Item {
        id: knob
        x: sl.leftPadding + sl.visualPosition * (sl.availableWidth - width)
        y: sl.topPadding + (sl.availableHeight - height) / 2
        width: sl.knobWidth; height: sl.knobHeight
        z: 1
        // At rest: the white pill and its shadow, fading as the glass grows.
        Item {
            anchors.fill: parent
            opacity: 1 - Math.min(1, Math.max(0, sl.held))
            Rectangle {
                anchors.fill: parent; anchors.topMargin: 1; anchors.bottomMargin: -1
                radius: height / 2; color: Qt.rgba(0, 0, 0, 0.14)
            }
            Rectangle {
                anchors.fill: parent; radius: height / 2
                color: "white"
                border.width: 0.5; border.color: Qt.rgba(0, 0, 0, 0.06)
            }
        }
        // Held: the Liquid Glass capsule, centred on the knob.
        Item {
            id: glass
            readonly property real w: sl.knobWidth + (sl.glassWidth - sl.knobWidth) * sl.held
            readonly property real h: sl.knobHeight + (sl.glassHeight - sl.knobHeight) * sl.held
            readonly property real r: h / 2
            x: (knob.width - w) / 2; y: (knob.height - h) / 2
            width: w; height: h
            visible: sl.held > 0.01
            opacity: Math.min(1, sl.held * 1.6)
            // A faint frost inside: the track shows through.
            Rectangle {
                anchors.fill: parent; radius: glass.r
                color: sl.dark ? Qt.rgba(1, 1, 1, 0.08) : Qt.rgba(1, 1, 1, 0.28)
            }
            // The dark hairline outside the rim.
            Rectangle {
                anchors.fill: parent; anchors.margins: -0.5
                radius: glass.r + 0.5
                color: "transparent"
                border.width: 0.6
                border.color: sl.dark ? Qt.rgba(0, 0, 0, 0.85) : Qt.rgba(0, 0, 0, 0.18)
            }
            // The lit rim: a one-point ring, lit from the top left.
            Shape {
                anchors.fill: parent
                preferredRendererType: Shape.CurveRenderer
                ShapePath {
                    strokeColor: "transparent"
                    fillRule: ShapePath.OddEvenFill
                    fillGradient: LinearGradient {
                        x1: 0; y1: 0
                        x2: glass.w * 0.55; y2: glass.h
                        GradientStop { position: 0.0; color: sl.dark ? Qt.rgba(0.62, 0.83, 0.96, 1) : Qt.rgba(1, 1, 1, 1) }
                        GradientStop { position: 0.35; color: sl.dark ? Qt.rgba(0.76, 0.84, 0.90, 0.9) : Qt.rgba(0.97, 0.98, 1, 0.95) }
                        GradientStop { position: 1.0; color: sl.dark ? Qt.rgba(0.62, 0.62, 0.64, 0.68) : Qt.rgba(0.82, 0.83, 0.86, 0.9) }
                    }
                    PathSvg { path: sl.capsule(0, 0, glass.w, glass.h) + " " + sl.capsule(1, 1, glass.w - 2, glass.h - 2) }
                }
            }
            // The sky-blue glint along the top, fading inward.
            Shape {
                anchors.fill: parent
                preferredRendererType: Shape.CurveRenderer
                opacity: sl.dark ? 1 : 0.35
                ShapePath {
                    strokeColor: "transparent"
                    fillRule: ShapePath.OddEvenFill
                    fillGradient: LinearGradient {
                        x1: 0; y1: 0; x2: 0; y2: glass.h * 0.5
                        GradientStop { position: 0.0; color: Qt.rgba(0.62, 0.81, 0.94, 0.9) }
                        GradientStop { position: 0.25; color: Qt.rgba(0.62, 0.81, 0.94, 0) }
                    }
                    PathSvg { path: sl.capsule(0, 0, glass.w, glass.h) + " " + sl.capsule(2.2, 2.2, glass.w - 4.4, glass.h - 4.4) }
                }
            }
        }
    }

    // A capsule (fully rounded rectangle) as an SVG path.
    function capsule(x, y, w, h) {
        const r = Math.min(w, h) / 2;
        return `M ${x + r} ${y} H ${x + w - r} A ${r} ${r} 0 0 1 ${x + w - r} ${y + h}`
             + ` H ${x + r} A ${r} ${r} 0 0 1 ${x + r} ${y} Z`;
    }
}
