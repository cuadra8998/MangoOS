// SPDX-License-Identifier: GPL-3.0-or-later
// A row of two SliderCells, as macOS 26 lays out Size | Magnification.
import QtQuick
import QtQuick.Layouts

Item {
    id: pair
    default property alias cells: cellRow.data
    property bool separator: false
    Layout.fillWidth: true
    implicitHeight: cellRow.implicitHeight + 18
    RowLayout {
        id: cellRow
        x: 10; y: 10
        width: parent.width - 20
        spacing: 28
    }
    Rectangle {
        visible: pair.separator
        anchors.bottom: parent.bottom
        anchors.left: parent.left; anchors.leftMargin: 12
        anchors.right: parent.right; anchors.rightMargin: 12
        height: 1
        color: Qt.rgba(0.5, 0.5, 0.5, 0.18)
    }
}
