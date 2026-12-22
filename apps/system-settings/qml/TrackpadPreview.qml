// SPDX-License-Identifier: GPL-3.0-or-later
// Trackpad's two pictures above the settings, as on macOS 26: on the left the
// trackpad with the fingers doing the gesture under the pointer, on the right
// a small desktop doing what the gesture does. Each tile 225 × 141 points,
// 10 apart (measured on macOS 26).
import QtQuick
import QtQuick.Layouts
import org.kde.kirigami as Kirigami

RowLayout {
    id: preview
    // point, secondary, tap, drag, natural, speed, nc, fullscreen, mission,
    // expose, launchpad, desktop
    property string gesture: "point"
    readonly property bool dark: Kirigami.ColorUtils.brightnessForColor(Kirigami.Theme.backgroundColor) === Kirigami.ColorUtils.Dark
    Layout.fillWidth: true
    spacing: 10

    // One loop of the gesture: fingers land, move, lift, then a pause.
    property real t: 0
    onGestureChanged: { loop.restart(); }
    SequentialAnimation {
        id: loop
        running: preview.visible
        loops: Animation.Infinite
        NumberAnimation { target: preview; property: "t"; from: 0; to: 1; duration: 1500; easing.type: Easing.InOutQuad }
        PauseAnimation { duration: 700 }
    }
    // How far into the gesture the fingers are (0 resting, 1 done), and
    // whether they are down.
    readonly property real move: Math.min(1, Math.max(0, (t - 0.15) / 0.7))
    readonly property bool down: t > 0.08 && t < 0.92

    readonly property var fingers: ({
        point: 1, secondary: 2, tap: 1, drag: 1, natural: 2, speed: 2,
        nc: 2, fullscreen: 3, mission: 3, expose: 3, launchpad: 4, desktop: 4
    })
    // Where finger i is (0..1 across the trackpad) at progress m.
    function finger(i, m) {
        const n = fingers[gesture] || 1;
        const spread = (i - (n - 1) / 2) * 0.13;
        switch (gesture) {
        case "point": return {x: 0.5 + 0.22 * Math.cos(m * 2 * Math.PI), y: 0.45 + 0.18 * Math.sin(m * 2 * Math.PI)};
        case "secondary": case "tap": return {x: 0.5 + spread, y: 0.5};
        case "drag": return {x: 0.3 + 0.4 * m, y: 0.55 - 0.15 * m};
        case "natural": case "speed": return {x: 0.5 + spread, y: 0.72 - 0.44 * m};
        case "nc": return {x: 0.94 - 0.5 * m, y: 0.45 + spread * 1.6};
        case "fullscreen": return {x: 0.72 - 0.44 * m + spread, y: 0.5};
        case "mission": return {x: 0.5 + spread, y: 0.75 - 0.5 * m};
        case "expose": return {x: 0.5 + spread, y: 0.25 + 0.5 * m};
        case "launchpad": case "desktop": {
            // the thumb below, three fingers above; pinch draws them in
            const k = gesture === "launchpad" ? 1 - m : m;
            const r = 0.12 + 0.2 * k;
            const angle = i === 0 ? Math.PI / 2 : -Math.PI / 2 + (i - 2) * 0.55;
            return {x: 0.5 + r * Math.cos(angle) * 1.3, y: 0.5 + r * Math.sin(angle)};
        }
        }
        return {x: 0.5, y: 0.5};
    }

    // ---- The trackpad ----
    Rectangle {
        Layout.fillWidth: true
        Layout.preferredWidth: 1
        Layout.preferredHeight: 141
        radius: 10
        color: preview.dark ? Qt.rgba(1, 1, 1, 0.05) : Qt.rgba(0, 0, 0, 0.035)
        Rectangle {
            id: pad
            anchors.centerIn: parent
            width: 97; height: 73
            radius: 8
            color: "transparent"
            border.width: 1.5
            border.color: preview.dark ? Qt.rgba(1, 1, 1, 0.45) : Qt.rgba(0, 0, 0, 0.32)
            Repeater {
                model: preview.fingers[preview.gesture] || 1
                delegate: Rectangle {
                    required property int index
                    readonly property var at: preview.finger(index, preview.move)
                    // a tap or click: the fingers press and lift
                    readonly property bool tapping: preview.gesture === "tap" || preview.gesture === "secondary"
                    width: 7; height: 7; radius: 3.5
                    x: at.x * pad.width - width / 2
                    y: at.y * pad.height - height / 2
                    color: Kirigami.Theme.highlightColor
                    opacity: preview.gesture === "point" ? 1 : preview.down ? 1 : 0
                    scale: tapping && preview.move > 0.3 && preview.move < 0.6 ? 1.6 : 1
                    Behavior on opacity { NumberAnimation { duration: 120 } }
                    Behavior on scale { NumberAnimation { duration: 120 } }
                }
            }
        }
    }

    // ---- The desktop ----
    Rectangle {
        id: screen
        Layout.fillWidth: true
        Layout.preferredWidth: 1
        Layout.preferredHeight: 141
        radius: 4
        clip: true
        gradient: Gradient {
            GradientStop { position: 0; color: "#4f9ce6" }
            GradientStop { position: 1; color: "#6fb2ee" }
        }
        readonly property real m: preview.move
        // the menu bar
        Rectangle { width: parent.width; height: 5; color: Qt.rgba(1, 1, 1, 0.35) }

        // A document window with three shapes, as in macOS's picture.
        Item {
            id: desk
            width: parent.width; height: parent.height
            x: preview.gesture === "fullscreen" ? -screen.m * width * 0.35 : 0
            Rectangle {
                id: window
                readonly property real away: preview.gesture === "desktop" ? screen.m : 0
                readonly property real small: preview.gesture === "mission" || preview.gesture === "expose" ? screen.m : 0
                x: 14 + away * 120 - small * 4; y: 12 + away * -90
                width: parent.width - 28; height: 100
                scale: 1 - small * 0.25
                radius: 3
                color: "#f4f6f9"
                opacity: preview.gesture === "launchpad" ? 1 - screen.m * 0.8 : 1
                Column {
                    x: 14; y: 10; spacing: 3
                    Repeater {
                        model: [0.6, 0.45, 0.55]
                        delegate: Rectangle { required property real modelData; width: window.width * modelData; height: 3; radius: 1.5; color: "#c6ccd4" }
                    }
                }
                Row {
                    anchors.horizontalCenter: parent.horizontalCenter
                    y: 38; spacing: 8
                    Rectangle { width: 26; height: 26; radius: 13; color: "#7d6bf0" }
                    Rectangle { width: 26; height: 26; radius: 6; color: "#46b8f0" }
                    Canvas {
                        width: 28; height: 26
                        onPaint: {
                            const c = getContext("2d");
                            c.fillStyle = "#f2553a"; c.beginPath();
                            c.moveTo(14, 1); c.lineTo(27, 25); c.lineTo(1, 25); c.closePath(); c.fill();
                        }
                    }
                }
            }
            // the next desktop, for the three-finger swipe
            Rectangle {
                visible: preview.gesture === "fullscreen"
                x: parent.width + 6; y: 0
                width: parent.width; height: parent.height
                color: "#3c86d6"
            }
        }

        // Launchpad: a grid of apps fades in.
        Grid {
            anchors.centerIn: parent
            visible: preview.gesture === "launchpad"
            opacity: screen.m
            columns: 5; spacing: 9
            Repeater {
                model: 15
                delegate: Rectangle {
                    required property int index
                    width: 16; height: 16; radius: 4
                    color: ["#ff9f0a", "#30d158", "#0a84ff", "#ff375f", "#bf5af2"][index % 5]
                }
            }
        }

        // Notification Center slides in from the right.
        Column {
            visible: preview.gesture === "nc"
            x: parent.width - (width + 6) * screen.m
            y: 9; spacing: 4
            width: 64
            Repeater {
                model: [14, 14, 30]
                delegate: Rectangle { required property int modelData; width: 64; height: modelData; radius: 5; color: Qt.rgba(1, 1, 1, 0.8) }
            }
        }

        // The Dock.
        Rectangle {
            anchors.horizontalCenter: parent.horizontalCenter
            anchors.bottom: parent.bottom; anchors.bottomMargin: 4
            width: dockRow.width + 8; height: 14; radius: 4
            color: Qt.rgba(1, 1, 1, 0.45)
            Row {
                id: dockRow
                anchors.centerIn: parent
                spacing: 2
                Repeater {
                    model: ["#ff9f0a", "#ffd60a", "#ff375f", "#30d158", "#ffd60a", "#ffffff", "#64d2ff", "#5e5ce6", "#8e8e93", "#30d158", "#636366"]
                    delegate: Rectangle { required property string modelData; width: 9; height: 9; radius: 2.5; color: modelData }
                }
            }
        }
    }
}
