// SPDX-License-Identifier: GPL-3.0-or-later
// A macOS list box: a bordered list with a highlighted row and a scroll bar.
import QtQuick
import QtQuick.Controls.Basic

Rectangle {
    id: box
    property alias model: list.model
    property string textRole: "name"
    property int currentIndex: 0
    property bool centered: false
    property bool focusRing: false
    property real rowHeight: 24.5
    property int fontSize: 14
    property real textOffset: 0
    property color highlight: Theme.listHighlight
    property color highlightText: Theme.text
    signal activated(int index)
    color: Theme.field
    border.color: focusRing ? "#5d8fd8" : Theme.fieldEdge
    border.width: focusRing ? 2 : 1
    clip: true

    ListView {
        id: list
        anchors.fill: parent
        anchors.margins: box.border.width
        currentIndex: box.currentIndex
        boundsBehavior: Flickable.StopAtBounds
        highlightMoveDuration: 0
        focus: true
        keyNavigationEnabled: true
        onCurrentIndexChanged: if (currentIndex !== box.currentIndex) { box.currentIndex = currentIndex; box.activated(currentIndex); }
        ScrollBar.vertical: ScrollBar {
            policy: ScrollBar.AlwaysOn
            width: 11
            contentItem: Rectangle { implicitWidth: 7; radius: 3.5; color: Theme.dark ? "#8a8a8a" : "#6e6e6e" }
            background: Rectangle { color: Theme.dark ? "#2a2a2a" : "#f7f7f7" }
        }
        delegate: Rectangle {
            required property int index
            required property var modelData
            width: list.width
            height: box.rowHeight
            color: index === box.currentIndex ? box.highlight : "transparent"
            Text {
                anchors.verticalCenter: parent.verticalCenter
                anchors.verticalCenterOffset: box.textOffset
                x: box.centered ? (parent.width - 11 - width) / 2 : 7
                text: typeof modelData === "string" ? modelData : modelData[box.textRole]
                font.family: Theme.font
                font.pixelSize: box.fontSize
                color: index === box.currentIndex ? box.highlightText : Theme.text
            }
            MouseArea {
                anchors.fill: parent
                onClicked: { box.currentIndex = index; box.activated(index); }
            }
        }
    }
    function positionAt(i) { list.positionViewAtIndex(i, ListView.Beginning); }
}
