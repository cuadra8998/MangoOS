// SPDX-License-Identifier: GPL-3.0-or-later
// A page's header, as in macOS Tahoe's General and Focus: its own rounded
// card with the icon, a large bold title and a short description.
// Sizes measured off macOS 26 (in points); text sized to take the same
// width as there (Inter runs wider than SF Pro).
import QtQuick
import QtQuick.Controls as QQC2
import QtQuick.Layouts
import org.kde.kirigami as Kirigami

Rectangle {
    id: header
    property string title
    property string text
    property var iconSource
    property color tint: "#8e8e93"
    property real iconScale: 0.6
    readonly property bool dark: Kirigami.ColorUtils.brightnessForColor(Kirigami.Theme.backgroundColor) === Kirigami.ColorUtils.Dark
    Layout.fillWidth: true
    Layout.topMargin: -6
    Layout.bottomMargin: -5
    implicitHeight: column.implicitHeight + 42
    radius: 14
    // The same fill as the groups below it.
    color: dark ? Qt.rgba(1, 1, 1, 0.033) : Qt.rgba(0, 0, 0, 0.016)
    border.width: 1
    border.color: dark ? Qt.rgba(1, 1, 1, 0.05) : Qt.rgba(0, 0, 0, 0.06)

    ColumnLayout {
        id: column
        x: 24; y: 24
        width: parent.width - 48
        spacing: 6
        Rectangle {
            Layout.alignment: Qt.AlignHCenter
            implicitWidth: 52; implicitHeight: 52
            radius: 12
            // macOS's app-icon tiles: lit from the top
            gradient: Gradient {
                GradientStop { position: 0; color: Qt.lighter(header.tint, 1.18) }
                GradientStop { position: 1; color: Qt.darker(header.tint, 1.08) }
            }
            Kirigami.Icon {
                anchors.centerIn: parent
                width: 52 * header.iconScale; height: width
                source: header.iconSource
                isMask: true
                color: "white"
            }
        }
        QQC2.Label {
            Layout.alignment: Qt.AlignHCenter
            Layout.topMargin: 4
            text: header.title
            font.pixelSize: 21
            font.weight: Font.Bold
        }
        QQC2.Label {
            Layout.fillWidth: true
            horizontalAlignment: Text.AlignHCenter
            Layout.topMargin: -6
            wrapMode: Text.Wrap
            opacity: 0.6
            font.pixelSize: 12
            lineHeight: 1.15
            text: header.text
        }
    }
}
