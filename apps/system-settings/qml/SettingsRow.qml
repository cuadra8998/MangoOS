// SPDX-License-Identifier: GPL-3.0-or-later
// One row in a settings group: label (and optional description) on the
// left, a control on the right, a hairline separator below.
import QtQuick
import QtQuick.Controls as QQC2
import QtQuick.Layouts
import org.kde.kirigami as Kirigami

Item {
    id: row
    property string label
    property string description
    property bool separator: true
    // Optional picture on the left (Users & Groups): a photo, initials, or an icon.
    property string avatar
    property string avatarName
    property string avatarIcon
    // A status dot before the description (green connected, red off...), as in macOS's network lists.
    property color dot: "transparent"
    readonly property bool hasAvatar: avatarName !== "" || avatarIcon !== ""
    default property alias control: slot.data
    Layout.fillWidth: true
    implicitHeight: Math.max(hasAvatar ? 52 : 38, texts.implicitHeight + 18, slot.childrenRect.height + 14)

    // A symbolic icon sits on a coloured tile, as in macOS's lists; device
    // icons (headphones, phones) and people show as they are.
    property color avatarTint: "#0a84ff"
    readonly property bool tiled: avatarIcon !== "" && avatarIcon.endsWith("-symbolic")
    Rectangle {
        id: picture
        visible: row.hasAvatar
        anchors.left: parent.left
        anchors.leftMargin: 12
        anchors.verticalCenter: parent.verticalCenter
        width: row.tiled ? 30 : 34; height: width
        radius: row.tiled ? 8 : width / 2
        color: row.tiled ? row.avatarTint : "transparent"
        // macOS's tiles are lit from the top
        gradient: row.tiled ? tileLight : null
        Gradient {
            id: tileLight
            GradientStop { position: 0; color: Qt.lighter(row.avatarTint, 1.15) }
            GradientStop { position: 1; color: Qt.darker(row.avatarTint, 1.05) }
        }
        Kirigami.Icon {
            visible: row.avatarIcon !== ""
            anchors.centerIn: parent
            width: row.tiled ? 18 : 30; height: width
            source: row.avatarIcon
            isMask: row.tiled
            color: "white"
        }
        Kirigami.Avatar {
            visible: row.avatarIcon === ""
            anchors.fill: parent
            source: row.avatar
            name: row.avatarName
        }
    }

    ColumnLayout {
        id: texts
        anchors.left: parent.left
        anchors.leftMargin: row.hasAvatar ? 58 : 14
        anchors.right: slot.left
        anchors.rightMargin: 12
        // macOS 26 puts the label at the top of a row whose control is tall
        // (Appearance's pictures, the colour dots), else in the middle.
        y: !row.hasAvatar && slot.height > 30 ? 10 : (row.height - height) / 2
        spacing: 1
        QQC2.Label {
            Layout.fillWidth: true
            text: row.label
            wrapMode: Text.Wrap
        }
        RowLayout {
            Layout.fillWidth: true
            visible: row.description !== ""
            spacing: 5
            Rectangle { visible: row.dot.a > 0; width: 7; height: 7; radius: 3.5; color: row.dot }
        QQC2.Label {
            Layout.fillWidth: true
            text: row.description
            wrapMode: Text.Wrap
            opacity: 0.55
            font.pointSize: Kirigami.Theme.smallFont.pointSize
        }
        }
    }
    Item {
        id: slot
        anchors.right: parent.right
        anchors.rightMargin: 14
        anchors.verticalCenter: parent.verticalCenter
        width: childrenRect.width
        height: childrenRect.height
    }
    Rectangle {
        visible: row.separator
        anchors.bottom: parent.bottom
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.leftMargin: row.hasAvatar ? 58 : 12
        anchors.rightMargin: 12
        height: 1
        color: Qt.rgba(0.5, 0.5, 0.5, 0.18)
    }
}
