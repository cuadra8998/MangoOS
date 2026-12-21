// SPDX-License-Identifier: GPL-3.0-or-later
// One row of a macOS menu: a monochrome icon, the label, an optional check
// or submenu chevron; the hover is an accent-coloured rounded bar.
import QtQuick
import QtQuick.Controls as QQC2
import org.kde.kirigami as Kirigami

QQC2.MenuItem {
    id: item
    property string detail
    // macOS 26: 22-point rows, the menu as wide as its longest label.
    implicitHeight: visible ? 22 : 0
    leftPadding: 8
    rightPadding: 8
    contentItem: Item {
        implicitWidth: label.implicitWidth + 40 + (item.subMenu ? 18 : 0)
        Text {
            visible: item.checked
            anchors.verticalCenter: parent.verticalCenter
            text: "✓"
            color: item.highlighted && item.enabled ? "white" : Ink.text
            font.pixelSize: 13
        }
        Kirigami.Icon {
            visible: !item.checked && item.icon.name !== ""
            anchors.verticalCenter: parent.verticalCenter
            width: 14; height: 14
            source: item.icon.name
            isMask: true
            color: item.highlighted && item.enabled ? "white" : Ink.text
            opacity: item.enabled ? 0.9 : 0.35
        }
        Text {
            id: label
            x: 22
            anchors.verticalCenter: parent.verticalCenter
            width: Math.min(implicitWidth, 300)
            elide: Text.ElideRight
            text: item.text
            color: item.highlighted && item.enabled ? "white" : Ink.text
            opacity: item.enabled ? 1 : 0.35
            font.pixelSize: 13
        }
        Text {
            visible: !!item.subMenu
            anchors.right: parent.right
            anchors.verticalCenter: parent.verticalCenter
            text: "›"
            color: item.highlighted && item.enabled ? "white" : Ink.text
            opacity: 0.8
            font.pixelSize: 16
        }
    }
    indicator: Item { implicitWidth: 0 }
    arrow: Item { implicitWidth: 0 }
    background: Rectangle {
        radius: 5
        color: item.highlighted && item.enabled ? Kirigami.Theme.highlightColor : "transparent"
    }
}
