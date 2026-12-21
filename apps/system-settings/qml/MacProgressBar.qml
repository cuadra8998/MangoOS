// SPDX-License-Identifier: GPL-3.0-or-later
// macOS 26's progress bar (Software Update): a 6-point rounded track, the
// accent filling it from the left. value is 0..1.
import QtQuick
import org.kde.kirigami as Kirigami

Rectangle {
    id: bar
    property real value: 0
    readonly property bool dark: Kirigami.ColorUtils.brightnessForColor(Kirigami.Theme.backgroundColor) === Kirigami.ColorUtils.Dark
    implicitHeight: 6
    radius: height / 2
    color: dark ? Qt.rgba(1, 1, 1, 0.14) : Qt.rgba(0, 0, 0, 0.09)
    Rectangle {
        height: parent.height
        radius: parent.radius
        width: Math.max(height, parent.width * Math.min(1, Math.max(0, bar.value)))
        visible: bar.value > 0
        color: Kirigami.Theme.highlightColor
        Behavior on width { NumberAnimation { duration: 400; easing.type: Easing.OutCubic } }
    }
}
