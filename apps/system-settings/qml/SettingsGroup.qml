// SPDX-License-Identifier: GPL-3.0-or-later
// Rounded group of rows with an optional title above it (macOS style).
import QtQuick
import QtQuick.Controls as QQC2
import QtQuick.Layouts
import org.kde.kirigami as Kirigami

ColumnLayout {
    id: group
    property string title
    property string footer
    default property alias rows: inner.data
    Layout.fillWidth: true
    Layout.topMargin: title ? 18 : 4  // groups 10 points apart, as on macOS
    spacing: 6
    readonly property bool dark: Kirigami.ColorUtils.brightnessForColor(Kirigami.Theme.backgroundColor) === Kirigami.ColorUtils.Dark

    QQC2.Label {
        visible: group.title !== ""
        text: group.title
        font.weight: Font.DemiBold
        Layout.leftMargin: 4
    }
    Rectangle {
        Layout.fillWidth: true
        implicitHeight: inner.implicitHeight
        radius: 14
        // Tahoe: groups a shade lighter than the window in dark, darker in light.
        color: group.dark ? Qt.rgba(1, 1, 1, 0.065) : Qt.rgba(0, 0, 0, 0.04)
        border.width: 1
        border.color: group.dark ? Qt.rgba(1, 1, 1, 0.05) : Qt.rgba(0, 0, 0, 0.06)
        ColumnLayout {
            id: inner
            anchors.fill: parent
            spacing: 0
        }
    }
    QQC2.Label {
        visible: group.footer !== ""
        text: group.footer
        wrapMode: Text.Wrap
        opacity: 0.55
        font.pointSize: Kirigami.Theme.smallFont.pointSize
        Layout.fillWidth: true
        Layout.leftMargin: 4
    }
}
