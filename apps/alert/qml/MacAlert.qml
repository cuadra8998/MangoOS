// SPDX-License-Identifier: GPL-3.0-or-later
// A macOS 26 alert panel, shared by MangoOS's system alerts (Shut Down,
// Restart, Log Out, "The window is not responding"). Measured from macOS 26
// screenshots at 1x: a 260-point panel with 26-point corners; the 64-point
// icon (with an optional app badge) and the text 22 points in from the left;
// the title 13-point bold, the message 13-point, both on 16-point lines; an
// optional checkbox; the buttons as 28-point pills 6 points apart and 16
// points in from the edges, the default one in the accent colour, a 12-point
// gap before a button that starts a new group. The window behind it is
// transparent: KWin's glass shows through the panel.
import QtQuick
import QtQuick.Controls as QQC2
import org.kde.kirigami as Kirigami

Item {
    id: alert
    // The picture: an icon name or URL; badge: the app's icon, bottom right.
    property string icon
    property string badge
    // Draw the icon inside a grey disc (the Shut Down alert's power symbol).
    property bool iconDisc: false
    property string title
    property string message
    property string checkText
    property bool checked: false
    // [{text, primary: bool, destructive: bool (red: erasing, deleting),
    //   group: bool (a gap before it)}]
    property var buttons: []
    // Text fields and such, under the message (Recovery's Wi-Fi password).
    property alias fields: fieldSlot.data
    property bool dark: Kirigami.ColorUtils.brightnessForColor(Kirigami.Theme.backgroundColor) === Kirigami.ColorUtils.Dark
    readonly property color ink: dark ? "#ffffff" : "#000000"
    readonly property color accent: Kirigami.Theme.highlightColor
    signal clicked(int index)
    // Held and dragged anywhere but a button, the alert moves, as macOS
    // alerts do: dx/dy is how far the pointer went since the last step, for
    // the window to follow.
    signal dragged(real dx, real dy)

    implicitWidth: 260
    implicitHeight: column.y + column.height + 16

    MouseArea {
        anchors.fill: parent
        z: -1
        property point from
        onPressed: mouse => from = Qt.point(mouse.x, mouse.y)
        onPositionChanged: mouse => {
            if (pressed) alert.dragged(mouse.x - from.x, mouse.y - from.y);
        }
    }

    // The panel: About This Computer's glass. KWin draws the "about"
    // material behind it; over that, the About window's own tint, edge line
    // and lit rim (the globalmenu's AboutWindow.qml), with an alert's corners.
    Rectangle {
        anchors.fill: parent
        radius: 26
        color: alert.dark ? Qt.rgba(0.02, 0.02, 0.03, 0.66) : Qt.rgba(0.96, 0.96, 0.97, 0.62)
        border.width: 1
        border.color: alert.dark ? Qt.rgba(0, 0, 0, 0.8) : Qt.rgba(0, 0, 0, 0.14)
        antialiasing: true
        Rectangle {
            visible: alert.dark
            anchors.fill: parent
            anchors.margins: 1
            radius: parent.radius - 1
            color: "transparent"
            border.width: 1
            border.color: Qt.rgba(1, 1, 1, 0.3)
            antialiasing: true
        }
        Rectangle {
            visible: alert.dark
            x: parent.radius; y: 1
            width: parent.width - 2 * parent.radius; height: 1
            color: Qt.rgba(1, 1, 1, 0.1)
        }
    }

    Item {
        id: picture
        x: 22; y: 22
        width: 64; height: 64
        Rectangle {
            visible: alert.iconDisc
            anchors.fill: parent
            radius: width / 2
            color: alert.dark ? "#6e6e73" : "#8e8e93"
        }
        // macOS's caution sign (caution.svg), the full 64 points.
        Image {
            visible: alert.icon === "caution"
            anchors.fill: parent
            source: "caution.svg"
            sourceSize: Qt.size(width * 2, height * 2)
            smooth: true
        }
        Kirigami.Icon {
            visible: alert.icon !== "caution"
            anchors.centerIn: parent
            width: alert.iconDisc ? 38 : parent.width
            height: width
            source: alert.icon
            isMask: alert.iconDisc
            color: "white"
        }
        Kirigami.Icon {
            visible: alert.badge !== ""
            x: parent.width - width + 4; y: parent.height - height + 4
            width: 32; height: 32
            source: alert.badge
        }
    }

    Column {
        id: column
        x: 22
        y: picture.y + picture.height + 18
        width: alert.width - 44
        spacing: 0
        Text {
            width: parent.width
            text: alert.title
            visible: text !== ""
            wrapMode: Text.Wrap
            color: alert.ink
            font.pixelSize: 13
            font.weight: Font.Bold
            lineHeightMode: Text.FixedHeight
            lineHeight: 16
        }
        Item { width: 1; height: alert.message !== "" ? 9 : 0 }
        Text {
            width: parent.width
            text: alert.message
            visible: text !== ""
            wrapMode: Text.Wrap
            color: alert.ink
            font.pixelSize: 13
            lineHeightMode: Text.FixedHeight
            lineHeight: 16
        }
        // Fields (a password, say), when an alert asks for some: none by default.
        Item { width: 1; height: fieldSlot.children.length > 0 ? 12 : 0 }
        Column {
            id: fieldSlot
            width: parent.width
            spacing: 8
        }
        Item { width: 1; height: alert.checkText !== "" ? 16 : 0 }
        // macOS's checkbox: a 14-point rounded square, the accent when on.
        Item {
            visible: alert.checkText !== ""
            width: parent.width
            height: 16
            Rectangle {
                id: box
                anchors.verticalCenter: parent.verticalCenter
                width: 14; height: 14
                radius: 3.5
                color: alert.checked ? alert.accent : (alert.dark ? Qt.rgba(1, 1, 1, 0.12) : "white")
                border.width: alert.checked ? 0 : 1
                border.color: alert.dark ? Qt.rgba(1, 1, 1, 0.2) : Qt.rgba(0, 0, 0, 0.22)
                Text {
                    anchors.centerIn: parent
                    visible: alert.checked
                    text: "✓"
                    color: "white"
                    font.pixelSize: 11
                    font.weight: Font.Bold
                }
            }
            Text {
                anchors.left: box.right
                anchors.leftMargin: 6
                anchors.verticalCenter: parent.verticalCenter
                text: alert.checkText
                color: alert.ink
                font.pixelSize: 13
            }
            MouseArea { anchors.fill: parent; onClicked: alert.checked = !alert.checked }
        }
        Item { width: 1; height: 16 }
        // The buttons, full width, stacked.
        Repeater {
            model: alert.buttons
            delegate: Item {
                id: slot
                required property var modelData
                required property int index
                x: -6
                width: alert.width - 32
                height: (index > 0 ? (modelData.group ? 12 : 6) : 0) + 28
                QQC2.AbstractButton {
                    id: pill
                    anchors.bottom: parent.bottom
                    width: parent.width
                    height: 28
                    text: slot.modelData.text
                    font.pixelSize: 13
                    onClicked: alert.clicked(slot.index)
                    contentItem: Text {
                        text: pill.text
                        font: pill.font
                        color: slot.modelData.primary || slot.modelData.destructive ? "white" : alert.ink
                        horizontalAlignment: Text.AlignHCenter
                        verticalAlignment: Text.AlignVCenter
                    }
                    background: Rectangle {
                        radius: height / 2
                        // macOS's system red for a destructive action.
                        color: slot.modelData.destructive ? (alert.dark ? "#ff453a" : "#ff3b30")
                            : slot.modelData.primary ? alert.accent
                            : (alert.dark ? Qt.rgba(1, 1, 1, 0.12) : Qt.rgba(0, 0, 0, 0.06))
                        Rectangle {
                            anchors.fill: parent
                            radius: parent.radius
                            color: pill.down ? Qt.rgba(0, 0, 0, 0.15) : "transparent"
                        }
                    }
                }
            }
        }
    }
}
