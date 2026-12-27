// SPDX-License-Identifier: GPL-3.0-or-later
// The icon for installing alongside another system: one rounded square,
// MangoOS's badge on the left half and the other system's icon on the right
// (Windows, or Tux for Linux), from the installed icon theme.
import QtQuick
import QtQuick.Effects

Item {
    id: split
    property string system: "Windows"   // "Windows" or "Linux"
    property int size: 86
    width: size; height: size
    readonly property string theme: "file:///usr/share/icons/MacTahoeLiquidKde-Icons/apps/scalable/"
    readonly property url icon: theme + (system === "Windows" ? "distributor-logo-windows.svg" : "preferences-system-linux.svg")

    Item {
        id: halves
        anchors.fill: parent
        visible: false
        layer.enabled: true
        // MangoOS: the badge's dark disc as a square, the logo in it.
        Rectangle {
            width: parent.width; height: parent.height
            color: "#1c1c1e"
            Image {
                // Centred in the left half.
                width: parent.width * 0.44; height: width
                x: parent.width * 0.25 - width / 2
                anchors.verticalCenter: parent.verticalCenter
                source: "../icons/mangoos-logo.svg"
                sourceSize: Qt.size(width * 2, height * 2)
            }
        }
        // The other system on the right half: the solid middle of its icon
        // (its mark whole, none of its rounded corners, rim or shadow), at
        // its own proportions, centred; above and below it, the icon's own
        // top and bottom colours carry on to the edges.
        Item {
            x: parent.width / 2
            width: parent.width / 2; height: parent.height
            clip: true
            Rectangle {
                anchors.fill: parent
                gradient: Gradient {
                    GradientStop { position: 0.3; color: split.system === "Windows" ? "#15afff" : "#fdfcfc" }
                    GradientStop { position: 0.7; color: split.system === "Windows" ? "#1560fe" : "#f1efeb" }
                }
            }
            Image {
                // The icon drawn at 0.84 of the square; of it, x 20-80% and y 8-88%
                // (inside its corners and rim).
                readonly property real drawn: split.size * 0.84
                width: drawn * 0.6; height: drawn * 0.8
                anchors.centerIn: parent
                source: split.icon
                sourceSize: Qt.size(400, 400)
                sourceClipRect: Qt.rect(80, 32, 240, 320)
            }
        }
        Rectangle {
            x: parent.width / 2 - 0.75
            width: 1.5; height: parent.height
            color: Qt.rgba(0, 0, 0, 0.55)
        }
    }
    Rectangle {
        id: shape
        anchors.fill: parent
        radius: split.size * 0.225   // Tahoe's app icon corner
        visible: false
        layer.enabled: true
    }
    MultiEffect {
        anchors.fill: parent
        source: halves
        maskEnabled: true
        maskSource: shape
    }
    // A hairline rim, as Tahoe's icons have.
    Rectangle {
        anchors.fill: parent
        radius: shape.radius
        color: "transparent"
        border.color: Qt.rgba(1, 1, 1, 0.12)
    }
}
