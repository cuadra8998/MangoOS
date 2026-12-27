// SPDX-License-Identifier: GPL-3.0-or-later
// The MangoOS badge, as About This Computer shows it next to the system's
// name: the MangoOS logo (the cat with its mango) in white on a dark disc,
// 13/16 of the disc. Recovery's installer, options and alerts show it where
// macOS shows its own.
import QtQuick

Item {
    id: badge
    property real size: 263
    width: size; height: size
    Rectangle {
        anchors.fill: parent
        radius: width / 2
        color: "#1c1c1e"
    }
    Image {
        anchors.centerIn: parent
        width: badge.size * 13 / 16; height: width
        source: "../icons/mangoos-logo.svg"
        sourceSize: Qt.size(Math.ceil(width * 2), Math.ceil(height * 2))
        smooth: true
    }
}
