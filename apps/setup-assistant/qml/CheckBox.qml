// SPDX-License-Identifier: GPL-3.0-or-later
// A macOS checkbox with its label.
import QtQuick
import QtQuick.Shapes

Row {
    id: box
    property bool checked: false
    property string text
    property int fontSize: 13
    property real boxSize: 14
    spacing: 7
    // As macOS 26 (measured from System Settings): a 14 pt box with 3 pt
    // corners; empty it's a flat grey fill with no edge, checked it's blue
    // with a white check. Larger boxes scale the same drawing.
    Rectangle {
        anchors.verticalCenter: parent.verticalCenter
        width: box.boxSize; height: box.boxSize
        radius: box.boxSize * 3 / 14
        color: box.checked ? Theme.control : (Theme.dark ? Qt.rgba(1, 1, 1, 0.1) : Qt.rgba(0, 0, 0, 0.09))
        Shape {
            visible: box.checked
            width: 14; height: 14
            anchors.centerIn: parent
            scale: box.boxSize / 14
            preferredRendererType: Shape.CurveRenderer
            ShapePath {
                strokeColor: "white"; strokeWidth: 1.7; fillColor: "transparent"
                capStyle: ShapePath.RoundCap; joinStyle: ShapePath.RoundJoin
                startX: 3.3; startY: 7.3
                PathLine { x: 5.9; y: 9.6 }
                PathLine { x: 10.1; y: 3.9 }
            }
        }
    }
    Text {
        anchors.verticalCenter: parent.verticalCenter
        text: box.text
        font.family: Theme.font
        font.pixelSize: box.fontSize
        color: Theme.text
    }
    TapHandler { onTapped: box.checked = !box.checked }
}
