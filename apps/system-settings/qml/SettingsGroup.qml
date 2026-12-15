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
    // macOS 26: groups 10 points apart; a title's centre 38 points below the
    // group above and 18 above its own. The page's first group starts at the top.
    // (the first one shown: pages keep hidden placeholders above it)
    readonly property bool first: {
        if (!parent) return false;
        for (const c of parent.children) if (c.visible) return c === group;
        return false;
    }
    Layout.topMargin: first ? (title ? 4 : 0) : (title ? 24 : 4)
    spacing: 6
    readonly property bool dark: Kirigami.ColorUtils.brightnessForColor(Kirigami.Theme.backgroundColor) === Kirigami.ColorUtils.Dark

    QQC2.Label {
        visible: group.title !== ""
        text: group.title
        font.weight: Font.DemiBold
        Layout.leftMargin: 10
        Layout.bottomMargin: 4
    }
    Rectangle {
        Layout.fillWidth: true
        implicitHeight: inner.implicitHeight
        radius: 14
        // macOS 26: groups a shade lighter than the window in dark (7 levels),
        // darker in light (251 on white).
        color: group.dark ? Qt.rgba(1, 1, 1, 0.033) : Qt.rgba(0, 0, 0, 0.016)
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
