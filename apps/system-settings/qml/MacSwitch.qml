// SPDX-License-Identifier: GPL-3.0-or-later
// macOS 26's switch, measured off its System Settings: a 36 × 16 track,
// accent blue when on, and a 20 × 12 white pill knob 2 points in.
import QtQuick
import QtQuick.Controls as QQC2
import org.kde.kirigami as Kirigami

QQC2.Switch {
    id: sw
    readonly property bool dark: Kirigami.ColorUtils.brightnessForColor(Kirigami.Theme.backgroundColor) === Kirigami.ColorUtils.Dark
    padding: 0
    spacing: 8
    implicitWidth: (text ? contentItem.implicitWidth + spacing : 0) + indicator.width
    implicitHeight: Math.max(indicator.height, text ? contentItem.implicitHeight : 0)
    indicator: Rectangle {
        x: sw.text ? sw.width - width : 0
        anchors.verticalCenter: parent.verticalCenter
        width: 36; height: 16; radius: 8
        opacity: sw.enabled ? 1 : 0.45
        color: sw.checked ? Kirigami.Theme.highlightColor
                          : (sw.dark ? Qt.rgba(1, 1, 1, 0.16) : Qt.rgba(0, 0, 0, 0.105))
        Behavior on color { ColorAnimation { duration: 140 } }
        Rectangle {
            id: knob
            y: 2
            x: sw.checked ? parent.width - width - 2 : 2
            width: 20; height: 12; radius: 6
            color: sw.dark && !sw.checked ? "#e6e6e6" : "white"
            Behavior on x { NumberAnimation { duration: 140; easing.type: Easing.OutCubic } }
        }
        // the knob's soft shadow
        Rectangle {
            z: -1
            x: knob.x; y: knob.y + 0.5
            width: knob.width; height: knob.height; radius: knob.radius
            color: Qt.rgba(0, 0, 0, sw.checked ? 0.18 : 0.12)
        }
    }
    contentItem: QQC2.Label {
        visible: sw.text !== ""
        text: sw.text
        verticalAlignment: Text.AlignVCenter
        rightPadding: sw.indicator.width + sw.spacing
    }
}
