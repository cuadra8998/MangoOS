// SPDX-License-Identifier: GPL-3.0-or-later
// macOS 26's slider: a 6-point track, accent blue up to the knob, and a
// 19 × 14 white pill knob with a soft shadow.
import QtQuick
import QtQuick.Controls as QQC2
import org.kde.kirigami as Kirigami

QQC2.Slider {
    id: sl
    readonly property bool dark: Kirigami.ColorUtils.brightnessForColor(Kirigami.Theme.backgroundColor) === Kirigami.ColorUtils.Dark
    padding: 0
    implicitWidth: 200
    implicitHeight: 18
    background: Rectangle {
        x: sl.leftPadding
        y: sl.topPadding + (sl.availableHeight - height) / 2
        width: sl.availableWidth; height: 6; radius: 3
        color: sl.dark ? Qt.rgba(1, 1, 1, 0.16) : Qt.rgba(0, 0, 0, 0.1)
        opacity: sl.enabled ? 1 : 0.45
        Rectangle {
            width: sl.handle.x - sl.leftPadding + sl.handle.width / 2
            height: parent.height; radius: 3
            color: Kirigami.Theme.highlightColor
        }
    }
    handle: Item {
        x: sl.leftPadding + sl.visualPosition * (sl.availableWidth - width)
        y: sl.topPadding + (sl.availableHeight - height) / 2
        width: 19; height: 14
        Rectangle {
            anchors.fill: parent; anchors.topMargin: 1; anchors.bottomMargin: -1
            radius: 7; color: Qt.rgba(0, 0, 0, 0.14)
        }
        Rectangle {
            anchors.fill: parent; radius: 7
            color: sl.pressed ? "#f2f2f2" : "white"
            border.width: 0.5; border.color: Qt.rgba(0, 0, 0, 0.06)
        }
    }
}
