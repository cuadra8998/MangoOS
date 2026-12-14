// SPDX-License-Identifier: GPL-3.0-or-later
// A row that opens a sub-page, as in macOS's General list: coloured icon
// tile, label, optional value on the right, chevron.
import QtQuick
import QtQuick.Controls as QQC2
import QtQuick.Layouts
import org.kde.kirigami as Kirigami

QQC2.ItemDelegate {
    id: row
    property string label
    property string value
    property string iconName
    property color tint: "#8e8e93"
    property bool separator: true
    Layout.fillWidth: true
    // macOS 26: 43-point rows, 20-point tiles; 13-point Inter takes the
    // width SF Pro's text does there.
    implicitHeight: 43
    leftPadding: 10; rightPadding: 10
    hoverEnabled: true
    readonly property bool dark: Kirigami.ColorUtils.brightnessForColor(Kirigami.Theme.backgroundColor) === Kirigami.ColorUtils.Dark
    background: Item {
        Rectangle {
            anchors.fill: parent
            color: Kirigami.Theme.textColor
            opacity: row.down ? 0.10 : row.hovered ? 0.05 : 0
        }
        // The divider spans the row, inset like the content (as on macOS).
        // (Inside the hover fill above it was as transparent as that.)
        Rectangle {
            visible: row.separator
            anchors.bottom: parent.bottom
            anchors.left: parent.left; anchors.leftMargin: row.leftPadding
            anchors.right: parent.right; anchors.rightMargin: row.rightPadding
            height: 1
            color: row.dark ? Qt.rgba(1, 1, 1, 0.12) : Qt.rgba(0, 0, 0, 0.1)
        }
    }
    contentItem: RowLayout {
        spacing: 10
        Rectangle {
            implicitWidth: 21; implicitHeight: 21
            radius: 5.5
            color: row.tint
            Kirigami.Icon {
                anchors.centerIn: parent
                width: 14; height: 14
                source: row.iconName
                isMask: true
                color: "white"
            }
        }
        QQC2.Label { text: row.label; Layout.fillWidth: true; elide: Text.ElideRight; font.pixelSize: 13 }
        QQC2.Label { visible: row.value !== ""; text: row.value; opacity: 0.55; font.pixelSize: 13 }
        Kirigami.Icon {
            implicitWidth: 14; implicitHeight: 14
            source: "go-next-symbolic"
            opacity: 0.45
        }
    }
}
