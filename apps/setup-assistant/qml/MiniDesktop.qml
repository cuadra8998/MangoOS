// SPDX-License-Identifier: GPL-3.0-or-later
// A tiny MangoOS desktop drawn in a Scene: a Pantry-like window and the Dock.
// Sized for the 198 x 152 appearance pictures; scale with `unit`.
import QtQuick

Item {
    id: desk
    property bool dark: false
    property real unit: width / 198
    property bool showWindow: true
    anchors.fill: parent

    // The window: sidebar on the left, traffic lights, a toolbar line.
    Rectangle {
        visible: desk.showWindow
        x: 29 * desk.unit; y: 22 * desk.unit
        width: 143 * desk.unit; height: 98 * desk.unit
        radius: 8 * desk.unit
        color: desk.dark ? "#222423" : "#fbfbfb"
        border.color: desk.dark ? Qt.rgba(1, 1, 1, 0.12) : Qt.rgba(0, 0, 0, 0.06)
        Rectangle {
            x: 3 * desk.unit; y: 3 * desk.unit
            width: 57 * desk.unit; height: parent.height - 6 * desk.unit
            radius: 6 * desk.unit
            color: desk.dark ? "#2e302f" : "#eef0ee"
            Rectangle {
                x: 4 * desk.unit; y: 17 * desk.unit
                width: 46 * desk.unit; height: 6 * desk.unit
                radius: 2 * desk.unit
                color: desk.dark ? "#3b3d3c" : "#e1e3e1"
            }
        }
        Row {
            x: 8 * desk.unit; y: 7 * desk.unit
            spacing: 2.6 * desk.unit
            Repeater {
                model: ["#ff5f57", "#febc2e", "#28c840"]
                Rectangle { required property string modelData; width: 4.4 * desk.unit; height: width; radius: width / 2; color: modelData }
            }
        }
    }
    // The Dock.
    Rectangle {
        x: 17 * desk.unit; y: 127 * desk.unit
        width: 162 * desk.unit; height: 23 * desk.unit
        radius: 9 * desk.unit
        color: Qt.rgba(1, 1, 1, desk.dark ? 0.22 : 0.4)
        border.color: Qt.rgba(1, 1, 1, 0.45)
        Row {
            anchors.verticalCenter: parent.verticalCenter
            x: 6 * desk.unit
            spacing: 4.6 * desk.unit
            Repeater {
                model: 9
                Rectangle {
                    required property int index
                    width: 12.4 * desk.unit; height: width
                    radius: 3.5 * desk.unit
                    color: Qt.rgba(1, 1, 1, desk.dark ? 0.45 : 0.75)
                    anchors.verticalCenter: parent.verticalCenter
                }
            }
        }
    }
}
