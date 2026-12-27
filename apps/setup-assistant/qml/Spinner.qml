// SPDX-License-Identifier: GPL-3.0-or-later
// macOS's small progress spinner: twelve spokes, fading round.
import QtQuick

Item {
    id: spin
    width: 16; height: 16
    property real phase: 0
    NumberAnimation on phase { from: 0; to: 12; duration: 1000; loops: Animation.Infinite; running: spin.visible }
    Repeater {
        model: 12
        Rectangle {
            required property int index
            x: spin.width / 2 - width / 2
            y: 0
            width: 1.6; height: spin.height * 0.28
            radius: width / 2
            color: Theme.body
            transform: Rotation { origin.x: 0.8; origin.y: spin.height / 2; angle: index * 30 }
            opacity: 0.2 + 0.8 * (((Math.floor(spin.phase) - index) % 12 + 12) % 12 === 0 ? 1 : Math.max(0, 1 - (((Math.floor(spin.phase) - index) % 12 + 12) % 12) / 8))
        }
    }
}
