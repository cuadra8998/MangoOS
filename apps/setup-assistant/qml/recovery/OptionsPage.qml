// SPDX-License-Identifier: GPL-3.0-or-later
// Recovery's window of options, as macOS Recovery's: a row for each, its
// icon, name and what it does; click one and Continue. Measured from macOS
// 26 Recovery: 490 x 450, rows of 94 pt, the chosen one on a lighter box.
// Where macOS restores from Time Machine, MangoOS starts the version of the
// system it had before its last update (bootc keeps it).
import QtQuick
import QtQuick.Effects
import ".."

Item {
    id: page
    signal open(string what)
    anchors.fill: parent

    readonly property string icons: "file:///usr/share/icons/MacTahoeLiquidKde-Icons-Regular-Dark/apps/256/"
    readonly property var options: [
        { id: "restore", title: qsTr("Restore a Previous Version"),
          text: qsTr("Start up the version of MangoOS you had before an update."),
          icon: icons + "deja-dup.png" },
        { id: "install", title: qsTr("Install MangoOS"),
          text: qsTr("Erase a disk and install a new copy of MangoOS on it."), badge: true },
        { id: "firefox", title: qsTr("Firefox"),
          text: qsTr("Browse the web to get help with your computer."),
          icon: icons + "firefox.png" },
        { id: "diskutility", title: qsTr("Disk Utility"),
          text: qsTr("Repair or erase a disk using Disk Utility."),
          icon: "../icons/disk-internal.svg" }
    ]
    property int current: 0
    function shot(parts) { if (parts[0] !== undefined) current = parseInt(parts[0]); }

    // It opens as a MangoOS window does.
    OpenAnimation { id: opening; target: sheet }
    Component.onCompleted: if (shotPage === "") opening.start()
    RectangularShadow {
        anchors.fill: sheet
        scale: sheet.scale
        opacity: sheet.opacity
        radius: sheet.radius
        blur: 30
        offset.y: 6
        color: Qt.rgba(0, 0, 0, 0.5)
    }
    Rectangle {
        id: sheet
        x: Math.round((parent.width - width) / 2)
        y: Math.round(win.windowTop(height))
        width: 490; height: 450
        radius: 12
        color: "#131313"
        border.color: Qt.rgba(1, 1, 1, 0.13)

        Column {
            x: 20; y: 20
            width: parent.width - 40
            Repeater {
                model: page.options
                Item {
                    id: row
                    required property var modelData
                    required property int index
                    width: parent.width
                    height: 94
                    Rectangle {
                        anchors.fill: parent
                        radius: 6
                        color: "#252525"
                        visible: page.current === row.index
                    }
                    Image {
                        visible: !row.modelData.badge
                        x: 20
                        anchors.verticalCenter: parent.verticalCenter
                        width: 53; height: 53
                        source: row.modelData.icon || ""
                        sourceSize: Qt.size(106, 106)
                        smooth: true
                        mipmap: true
                    }
                    MangoBadge {
                        visible: !!row.modelData.badge
                        x: 20
                        anchors.verticalCenter: parent.verticalCenter
                        size: 53
                    }
                    Text {
                        x: 98
                        y: 47 - 9 - height / 2
                        text: row.modelData.title
                        font.family: Theme.font
                        font.pixelSize: 13
                        font.weight: Font.Medium
                        color: "#e6e6e6"
                    }
                    Text {
                        x: 98
                        y: 47 + 8 - height / 2
                        width: parent.width - x - 16
                        elide: Text.ElideRight
                        text: row.modelData.text
                        font.family: Theme.font
                        font.pixelSize: 11
                        color: "#a3a3a3"
                    }
                    MouseArea {
                        anchors.fill: parent
                        onClicked: page.current = row.index
                        onDoubleClicked: page.open(row.modelData.id)
                    }
                }
            }
        }
        PushButton {
            anchors.right: parent.right; anchors.rightMargin: 20
            anchors.bottom: parent.bottom; anchors.bottomMargin: 20
            height: 22
            minWidth: 77
            fontSize: 12
            text: qsTr("Continue")
            onClicked: page.open(page.options[page.current].id)
        }
    }
    Keys.onUpPressed: current = Math.max(0, current - 1)
    Keys.onDownPressed: current = Math.min(options.length - 1, current + 1)
    Keys.onReturnPressed: open(options[current].id)
    focus: true
}
