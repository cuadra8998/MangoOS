// SPDX-License-Identifier: GPL-3.0-or-later
// macOS 26's colour well, measured off Accessibility > Display: a 45 × 23
// rounded plate with the colour inset 4 points in. Clicking it opens the
// Colors panel for this well; while the panel edits it the plate takes the
// accent colour.
import QtQuick
import org.kde.kirigami as Kirigami

Item {
    id: well
    property color color: "black"
    // The Colors panel is editing this well.
    property bool active: false
    signal clicked()
    readonly property bool dark: Kirigami.ColorUtils.brightnessForColor(Kirigami.Theme.backgroundColor) === Kirigami.ColorUtils.Dark
    implicitWidth: 45
    implicitHeight: 23

    Rectangle {
        anchors.fill: parent
        radius: 5
        color: well.active ? Qt.rgba(Kirigami.Theme.highlightColor.r, Kirigami.Theme.highlightColor.g,
                                     Kirigami.Theme.highlightColor.b, well.dark ? 0.55 : 0.45)
             : (well.dark ? Qt.rgba(1, 1, 1, 0.055) : Qt.rgba(0, 0, 0, 0.06))
        opacity: area.pressed ? 0.8 : 1
    }
    Rectangle {
        anchors.fill: parent
        anchors.margins: 4
        radius: 1.5
        color: well.color
        // a hairline so white on light (and black on dark) still shows its edge
        border.width: 0.5
        border.color: well.dark ? Qt.rgba(1, 1, 1, 0.08) : Qt.rgba(0, 0, 0, 0.12)
    }
    MouseArea {
        id: area
        anchors.fill: parent
        onClicked: well.clicked()
    }
}
