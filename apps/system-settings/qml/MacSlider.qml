// SPDX-License-Identifier: GPL-3.0-or-later
// A macOS settings slider: tick marks under the track and a word at each
// end ("Slow" … "Fast"). Continuous unless stepSize is set.
import QtQuick
import QtQuick.Controls as QQC2
import QtQuick.Layouts
import org.kde.kirigami as Kirigami

ColumnLayout {
    id: ms
    property real from: 0
    property real to: 1
    property real value: 0
    property real stepSize: 0
    property int ticks: 10
    property string leftText
    property string rightText
    property int sliderWidth: 240
    // The user let go of (or moved) the slider: the new value.
    signal moved(real value)
    spacing: 0
    MacSliderBar {
        id: slider
        Layout.preferredWidth: ms.sliderWidth
        from: ms.from; to: ms.to
        stepSize: ms.stepSize
        snapMode: ms.stepSize > 0 ? QQC2.Slider.SnapAlways : QQC2.Slider.NoSnap
        value: ms.value
        onMoved: ms.moved(value)
    }
    Item {
        Layout.preferredWidth: ms.sliderWidth
        implicitHeight: 6
        visible: ms.ticks > 1
        Repeater {
            model: ms.ticks
            Rectangle {
                required property int index
                // macOS 26: small dots under the track, one under each end of the knob's travel
                x: slider.knobWidth / 2 - 1.25 + index * (parent.width - slider.knobWidth) / (ms.ticks - 1)
                y: 2
                width: 2.5; height: 2.5; radius: 1.25
                color: Kirigami.Theme.textColor; opacity: 0.3
            }
        }
    }
    RowLayout {
        Layout.preferredWidth: ms.sliderWidth
        QQC2.Label { text: ms.leftText; opacity: 0.6; font.pointSize: Kirigami.Theme.smallFont.pointSize }
        Item { Layout.fillWidth: true }
        QQC2.Label { text: ms.rightText; opacity: 0.6; font.pointSize: Kirigami.Theme.smallFont.pointSize }
    }
}
