// SPDX-License-Identifier: GPL-3.0-or-later
// macOS's colour tags: small overlapping dots, and the colours by name.
import QtQuick

Row {
    id: dots
    property var tags: []
    property real size: 9
    spacing: -size * 0.35
    readonly property var swatches: ({
        "Red": "#ff453a", "Orange": "#ff9f0a", "Yellow": "#ffd60a", "Green": "#32d74b",
        "Blue": "#0a84ff", "Purple": "#bf5af2", "Gray": "#98989d",
    })
    Repeater {
        model: dots.tags.filter(t => dots.swatches[t] !== undefined)
        delegate: Rectangle {
            required property string modelData
            width: dots.size; height: dots.size; radius: dots.size / 2
            color: dots.swatches[modelData]
            // A ring in the surface colour cuts each dot out of the one behind it.
            border.color: Ink.window
            border.width: 1
        }
    }
}
