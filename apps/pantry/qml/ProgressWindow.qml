// SPDX-License-Identifier: GPL-3.0-or-later
// Pantry's progress window (macOS 26): one row per copy, move or trash
// that takes more than a moment - what, where, a bar, the amount and time
// left, and a stop button.
import QtQuick
import QtQuick.Controls as QQC2
import QtQuick.Window
import org.kde.kirigami as Kirigami
import org.kde.mac.tahoe.launcher as Native

Window {
    id: progress
    flags: Qt.Window | Qt.FramelessWindowHint
    color: "transparent"
    title: qsTr("Copy")
    width: 460
    height: 44 + Math.max(1, rows.length) * 66 + 10
    // Refresh times; only operations running for over half a second show.
    property var rows: []
    function refresh() { rows = host.operations.filter(o => o.age > 500); }
    Timer { interval: 400; repeat: true; running: host.operations.length > 0; onTriggered: progress.refresh() }
    Connections { target: host; function onOperationsChanged() { progress.refresh(); } }
    visible: rows.length > 0
    onVisibleChanged: if (visible) { x = (Screen.width - width) / 2; y = Screen.height * 0.22; }

    Native.ControlGlass {
        window: progress
        maskWindow: false
        surfaces: [{ x: 0, y: 0, width: progress.width, height: progress.height, radius: 18 }]
    }
    Rectangle {
        anchors.fill: parent
        radius: 18
        color: Ink.tint(0.86)
        border.color: Ink.wash(0.12)
    }
    Item {
        width: parent.width
        height: 38
        DragHandler { target: null; onActiveChanged: if (active) progress.startSystemMove() }
        Text {
            anchors.centerIn: parent
            text: progress.title
            color: Ink.text
            font.pixelSize: 13
            font.weight: Font.DemiBold
        }
    }
    Column {
        x: 16
        y: 42
        width: parent.width - 32
        Repeater {
            model: progress.rows
            delegate: Item {
                required property var modelData
                width: parent.width
                height: 66
                Kirigami.Icon {
                    id: kind
                    y: 10
                    width: 32; height: 32
                    source: "folder-documents"
                }
                Column {
                    anchors.left: kind.right
                    anchors.leftMargin: 12
                    anchors.right: stop.left
                    anchors.rightMargin: 10
                    y: 6
                    spacing: 5
                    Text {
                        width: parent.width
                        elide: Text.ElideMiddle
                        text: modelData.title
                        color: Ink.text
                        font.pixelSize: 13
                    }
                    Rectangle {
                        width: parent.width
                        height: 6
                        radius: 3
                        color: Ink.wash(0.14)
                        Rectangle {
                            width: parent.width * Math.max(0.02, modelData.percent / 100)
                            height: parent.height
                            radius: 3
                            color: Kirigami.Theme.highlightColor
                            Behavior on width { NumberAnimation { duration: 300 } }
                        }
                    }
                    Text {
                        text: modelData.detail
                        color: Ink.wash(0.55)
                        font.pixelSize: 11
                    }
                }
                Rectangle {
                    id: stop
                    anchors.right: parent.right
                    y: 14
                    width: 20; height: 20; radius: 10
                    color: stopMouse.containsMouse ? Ink.wash(0.3) : Ink.wash(0.16)
                    Text { anchors.centerIn: parent; text: "×"; color: Ink.text; font.pixelSize: 14 }
                    MouseArea { id: stopMouse; anchors.fill: parent; hoverEnabled: true; onClicked: host.stopOperation(modelData.id) }
                }
            }
        }
    }
}
