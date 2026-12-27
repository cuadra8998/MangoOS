// SPDX-License-Identifier: GPL-3.0-or-later
// A screen's symbol, drawn on stroke by stroke when it appears (as macOS's
// symbols draw on); filled parts fade in. The paths are in Symbols.js.
import QtQuick
import QtQuick.Shapes
import "Symbols.js" as Symbols

Item {
    id: symbol
    property string name
    property real drawn: 1
    property bool animate: true
    readonly property var data_: Symbols.symbols[name]
    readonly property real unit: data_ ? width / data_.size[0] : 1
    // The symbols' blue, lighter on dark panels (as macOS's).
    function tint(c) { return Theme.dark && c.toLowerCase() === "#0a6ef5" ? "#3b8cf5" : c; }

    Repeater {
        model: symbol.data_ ? symbol.data_.shapes : []
        Shape {
            id: part
            required property var modelData
            required property int index
            // Each part starts a little after the one before.
            readonly property real progress: Math.max(0, Math.min(1, (symbol.drawn * (1 + index * 0.08) - index * 0.08)))
            width: symbol.data_.size[0]
            height: symbol.data_.size[1]
            scale: symbol.unit
            transformOrigin: Item.TopLeft
            preferredRendererType: Shape.CurveRenderer
            // Opacity, not visible: parts shown later inside a hidden layer
            // (the recoloured dark symbols) would never reach the screen.
            opacity: progress > 0 ? (modelData.fill !== "" ? progress : 1) * modelData.opacity : 0
            ShapePath {
                strokeColor: part.modelData.stroke !== "" ? symbol.tint(part.modelData.stroke) : "transparent"
                strokeWidth: part.modelData.stroke !== "" ? part.modelData.width : 0
                fillColor: part.modelData.fill !== "" ? symbol.tint(part.modelData.fill) : "transparent"
                capStyle: ShapePath.RoundCap
                joinStyle: ShapePath.RoundJoin
                trim.start: 0
                trim.end: part.modelData.stroke !== "" ? part.progress : 1
                PathSvg { path: part.modelData.d }
            }
        }
    }
    NumberAnimation on drawn {
        id: drawOn
        running: false
        from: 0; to: 1
        duration: 650
        easing.type: Easing.OutCubic
    }
    // Draw on once the screen is showing: after the panel's reveal when
    // coming from hello (Main.qml's symbolDelay), otherwise at once.
    Timer {
        id: wait
        interval: typeof win !== "undefined" ? win.symbolDelay : 0
        onTriggered: drawOn.restart()
    }
    Component.onCompleted: if (animate && shotPage === "") { drawn = 0; wait.restart(); }
}
