// SPDX-License-Identifier: GPL-3.0-or-later
// One of macOS 26's side-by-side sliders (Desktop & Dock, Keyboard): the
// name above, the slider, and the words at its ends below.
import QtQuick
import QtQuick.Controls as QQC2
import QtQuick.Layouts
import org.kde.kirigami as Kirigami

ColumnLayout {
    id: cell
    property string label
    property string leftText
    property string rightText
    // A second word just right of the left one (Magnification's "Off  Small").
    property string leftText2
    property int ticks: 0
    default property alias slider: holder.data
    Layout.fillWidth: true
    Layout.preferredWidth: 1
    spacing: 1
    QQC2.Label { text: cell.label }
    Item {
        id: holder
        Layout.fillWidth: true
        // The slider inside (a MacSliderBar), for its height and knob width.
        readonly property Item bar: children.length ? children[0] : null
        implicitHeight: bar ? bar.implicitHeight : 22
        onChildrenChanged: { for (const c of children) { c.width = Qt.binding(() => holder.width); c.y = Qt.binding(() => (holder.height - c.height) / 2); } }
    }
    Item {
        Layout.fillWidth: true
        implicitHeight: 5
        visible: cell.ticks > 1
        Repeater {
            model: cell.ticks
            Rectangle {
                required property int index
                readonly property real knob: holder.bar && holder.bar.knobWidth ? holder.bar.knobWidth : 33
                x: knob / 2 - 1.25 + index * (parent.width - knob) / (cell.ticks - 1)
                y: 1
                width: 2.5; height: 2.5; radius: 1.25
                color: Kirigami.Theme.textColor; opacity: 0.3
            }
        }
    }
    RowLayout {
        Layout.fillWidth: true
        spacing: 8
        QQC2.Label { text: cell.leftText; opacity: 0.6; font.pointSize: Kirigami.Theme.smallFont.pointSize }
        QQC2.Label { visible: text !== ""; text: cell.leftText2; opacity: 0.6; font.pointSize: Kirigami.Theme.smallFont.pointSize }
        Item { Layout.fillWidth: true }
        QQC2.Label { text: cell.rightText; opacity: 0.6; font.pointSize: Kirigami.Theme.smallFont.pointSize }
    }
}
