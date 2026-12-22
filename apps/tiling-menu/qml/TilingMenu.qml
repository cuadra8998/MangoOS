// SPDX-License-Identifier: GPL-3.0-or-later
// MangoOS: macOS 26's green-button menu, a glass popover under the window's
// green button:
//   Move & Resize    Left, Right, Top, Bottom
//   Fill & Arrange   Fill, Left & Right, Left & Quarters, Quarters
//   Full Screen  >   Entire Screen, Left of Screen, Right of Screen
//   Move to <display>   (one row for each other display)
// Every size here is measured from Apple's menu (dark mode, 2.15 px per pt).
// Held open from the green button, a layout is chosen by letting go on it;
// let go on the button, the menu stays for a click. It closes once the
// pointer has left both the button and the menu, or on a click elsewhere.
import QtQuick
import QtQuick.Shapes
import QtQuick.Window
import org.kde.layershell as LayerShell

Window {
    id: win
    title: "mangoos-tiling-menu"
    color: "transparent"
    visible: false
    LayerShell.Window.scope: "mangoos-tiling-menu"
    LayerShell.Window.layer: LayerShell.Window.LayerOverlay
    LayerShell.Window.anchors: LayerShell.Window.AnchorTop | LayerShell.Window.AnchorBottom
                               | LayerShell.Window.AnchorLeft | LayerShell.Window.AnchorRight
    LayerShell.Window.exclusionZone: -1
    LayerShell.Window.keyboardInteractivity: LayerShell.Window.KeyboardInteractivityNone

    // ---- what the KWin script sent ----
    property var info: ({})
    readonly property var screens: info.screens || []
    readonly property bool fullScreen: !!info.fullScreen

    // ---- measured layout (points) ----
    readonly property real menuWidth: 214
    readonly property real radius: 11
    readonly property real pad: 4.65            // row highlight inset, and above/below rows
    readonly property real rowHeight: 22.3
    readonly property real rowPitch: 22.8
    readonly property real textX: 36.3
    readonly property real symbolX: 16.3
    readonly property real separatorY3: 179.1
    readonly property real menuHeight: screens.length > 0
        ? separatorY3 + pad + screens.length * rowPitch + 3.6
        : 152.1 + rowHeight + pad
    readonly property color ink: Qt.rgba(1, 1, 1, 0.9)
    readonly property color header: Qt.rgba(1, 1, 1, 0.28)
    readonly property color hairline: Qt.rgba(1, 1, 1, 0.14)
    readonly property color accent: "#2658cc"
    readonly property color selected: Qt.rgba(1, 1, 1, 0.22)

    // The panel's top-left, from the green button's centre.
    property real menuX: 0
    property real menuY: 0
    property real arrowX: 0
    property real arrowY: 0

    property bool overButton: false
    property bool overMenu: menuHover.hovered || subHover.hovered
    property bool submenuOpen: false
    // The item under the pointer, chosen if the held button is let go there.
    property string hotAction: ""

    function screenNamed(name) {
        for (const s of Qt.application.screens)
            if (s.name === name) return s;
        return Qt.application.screens[0];
    }

    function close() {
        closeTimer.stop();
        submenuOpen = false;
        hotAction = "";
        visible = false;
    }

    function choose(item) {
        close();
        menu.choose(item);
    }

    Timer {
        id: closeTimer
        interval: 250
        onTriggered: if (!win.overButton && !win.overMenu) win.close()
    }
    onOverMenuChanged: if (!overMenu && !overButton) closeTimer.restart(); else closeTimer.stop()

    Connections {
        target: menu
        function onShown(data) {
            win.info = data;
            win.screen = win.screenNamed(data.output);
            const sx = win.screen.virtualX, sy = win.screen.virtualY;
            win.arrowX = data.x - sx;
            win.arrowY = data.y - sy + 10.5;
            win.menuX = Math.max(8, Math.min(win.screen.width - win.menuWidth - 8, data.x - sx - 25.1));
            win.menuY = data.y - sy + 18.8;
            win.overButton = true;
            win.submenuOpen = false;
            closeTimer.stop();
            win.visible = true;
            win.updatePanels();
        }
        function onButtonEntered() { win.overButton = true; closeTimer.stop(); }
        function onButtonLeft() { win.overButton = false; closeTimer.restart(); }
        function onReleased() { if (win.visible && win.hotAction) win.choose(win.hotAction); }
        function onHidden() { win.close(); }
    }

    readonly property var mainPanel: ({ x: menuX, y: menuY, width: menuWidth, height: menuHeight,
                                        radius: radius, arrowX: arrowX, arrowY: arrowY })
    readonly property var subPanel: ({ x: menuX + menuWidth - pad, y: menuY + 152.1 - pad,
                                       width: 143.3, height: 3 * rowHeight + 2 * pad, radius: radius })
    function updatePanels() {
        if (visible)
            menu.setPanels(win, submenuOpen ? [mainPanel, subPanel] : [mainPanel]);
    }
    onMainPanelChanged: updatePanels()
    onSubmenuOpenChanged: updatePanels()

    // ---- pieces ----

    component Hairline: Rectangle {
        x: 15
        width: win.menuWidth - 30
        height: 0.5
        color: win.hairline
    }

    component Header: Text {
        property real capTop
        x: 15
        y: capTop + 8.46 - baselineOffset
        color: win.header
        font.pixelSize: 12
        font.weight: Font.Bold
    }

    component Tile: Item {
        id: tile
        property string action
        property alias tiles: icon.tiles
        property alias frame: icon.frame
        property int column
        x: 21.9 + column * 48.4
        width: icon.width
        height: icon.height
        Rectangle {
            anchors.centerIn: parent
            width: 38; height: 30; radius: 6
            color: win.accent
            visible: hover.hovered
        }
        LayoutIcon { id: icon; ink: win.ink; frame: win.ink }
        HoverHandler {
            id: hover; margin: 9
            onHoveredChanged: if (hovered) win.hotAction = tile.action; else if (win.hotAction === tile.action) win.hotAction = ""
        }
        TapHandler { margin: 9; onTapped: win.choose(tile.action) }
    }

    component Row: Item {
        id: row
        property string text
        property string action
        property bool chevron: false
        property bool open: false
        property alias symbol: symbolSlot.data
        x: win.pad
        width: parent.width - 2 * win.pad
        height: win.rowHeight
        readonly property bool hot: hover.hovered && !chevron
        Rectangle {
            anchors.fill: parent
            radius: 7
            color: row.hot ? win.accent : win.selected
            visible: row.hot || row.open
        }
        Item {
            id: symbolSlot
            x: win.symbolX - win.pad
            anchors.verticalCenter: parent.verticalCenter
            width: 12.5
            height: 10.7
        }
        Text {
            x: win.textX - win.pad
            y: 15.3 - baselineOffset
            text: row.text
            color: win.ink
            font.pixelSize: 13
        }
        Shape {
            visible: row.chevron
            x: row.width - (17.2 - win.pad) - 4.6
            y: (row.height - 9) / 2
            width: 4.6; height: 9
            preferredRendererType: Shape.CurveRenderer
            ShapePath {
                strokeColor: win.ink; strokeWidth: 1.6; fillColor: "transparent"
                capStyle: ShapePath.RoundCap; joinStyle: ShapePath.RoundJoin
                startX: 0.8; startY: 0.8
                PathLine { x: 3.8; y: 4.5 }
                PathLine { x: 0.8; y: 8.2 }
            }
        }
        HoverHandler {
            id: hover
            onHoveredChanged: if (hovered) win.hotAction = row.action; else if (win.hotAction === row.action) win.hotAction = ""
        }
        TapHandler { onTapped: if (row.action) win.choose(row.action) }
    }

    component SmallFrame: Rectangle {
        anchors.fill: parent
        radius: 2.4
        color: "transparent"
        border.width: 1.2
        border.color: win.ink
    }

    // ---- the menu ----

    Shape {
        // The panel's edge: a fine light line, as macOS draws it.
        anchors.fill: parent
        preferredRendererType: Shape.CurveRenderer
        ShapePath {
            fillColor: "transparent"
            strokeColor: Qt.rgba(1, 1, 1, 0.22)
            strokeWidth: 0.6
            PathSvg { path: win.visible ? menu.outline(win.mainPanel) : "" }
        }
    }

    Item {
        id: panel
        x: win.menuX
        y: win.menuY
        width: win.menuWidth
        height: win.menuHeight
        HoverHandler { id: menuHover }

        Header { capTop: 13.5; text: qsTr("Move & Resize") }
        Item {
            y: 38.6
            Tile { column: 0; action: "Left"; tiles: [{ x: 0, y: 0, w: 0.5, h: 1 }] }
            Tile { column: 1; action: "Right"; tiles: [{ x: 0.5, y: 0, w: 0.5, h: 1 }] }
            Tile { column: 2; action: "Top"; tiles: [{ x: 0, y: 0, w: 1, h: 0.5 }] }
            Tile { column: 3; action: "Bottom"; tiles: [{ x: 0, y: 0.5, w: 1, h: 0.5 }] }
        }
        Hairline { y: 73.0 }

        Header { capTop: 87; text: qsTr("Fill & Arrange") }
        Item {
            y: 112.1
            Tile { column: 0; action: "Fill"; tiles: [{ x: 0, y: 0, w: 1, h: 1 }] }
            Tile {
                column: 1; action: "Left & Right"; frame: Qt.rgba(1, 1, 1, 0.43)
                tiles: [{ x: 0, y: 0, w: 0.5, h: 1 }, { x: 0.5, y: 0, w: 0.5, h: 1, main: false }]
            }
            Tile {
                column: 2; action: "Left & Quarters"; frame: Qt.rgba(1, 1, 1, 0.43)
                tiles: [{ x: 0, y: 0, w: 0.5, h: 1 }, { x: 0.5, y: 0, w: 0.5, h: 0.5, main: false },
                        { x: 0.5, y: 0.5, w: 0.5, h: 0.5, main: false }]
            }
            Tile {
                column: 3; action: "Quarters"
                tiles: [{ x: 0, y: 0, w: 0.5, h: 0.5 }, { x: 0.5, y: 0, w: 0.5, h: 0.5 },
                        { x: 0, y: 0.5, w: 0.5, h: 0.5 }, { x: 0.5, y: 0.5, w: 0.5, h: 0.5 }]
            }
        }
        Hairline { y: 146.5 }

        Row {
            id: fullRow
            y: 152.1
            text: win.fullScreen ? qsTr("Exit Full Screen") : qsTr("Full Screen")
            action: win.fullScreen ? "Exit Full Screen" : ""
            chevron: !win.fullScreen
            open: win.submenuOpen
            symbol: [
                SmallFrame {},
                Rectangle { x: 5.65; width: 1.2; height: 10.7; color: win.ink }
            ]
            HoverHandler { onHoveredChanged: if (hovered && fullRow.chevron) win.submenuOpen = true }
        }

        Hairline { y: win.separatorY3; visible: win.screens.length > 0 }
        Repeater {
            model: win.screens
            Row {
                required property var modelData
                required property int index
                y: win.separatorY3 + win.pad + index * win.rowPitch + (win.rowPitch - win.rowHeight) / 2
                text: qsTr("Move to %1").arg(modelData.name)
                action: "Move to Display " + (modelData.index + 1)
                symbol: [
                    SmallFrame {},
                    Rectangle { x: 1.2; y: 1.2; width: 10.1; height: 8.3; radius: 1.2; color: Qt.rgba(1, 1, 1, 0.26) }
                ]
                HoverHandler { onHoveredChanged: if (hovered) win.submenuOpen = false }
            }
        }
        // Moving onto the tiles closes the submenu again.
        HoverHandler {
            target: null
            onPointChanged: if (hovered && point.position.y < 146.5) win.submenuOpen = false
        }
    }

    // ---- Full Screen's submenu ----

    Shape {
        anchors.fill: parent
        visible: win.submenuOpen
        preferredRendererType: Shape.CurveRenderer
        ShapePath {
            fillColor: "transparent"
            strokeColor: Qt.rgba(1, 1, 1, 0.22)
            strokeWidth: 0.6
            PathSvg { path: win.submenuOpen ? menu.outline(win.subPanel) : "" }
        }
    }
    Item {
        id: sub
        visible: win.submenuOpen
        x: win.subPanel.x
        y: win.subPanel.y
        width: win.subPanel.width
        height: win.subPanel.height
        HoverHandler { id: subHover }
        Row {
            y: win.pad
            text: qsTr("Entire Screen")
            action: "Full Screen"
            symbol: [SmallFrame {}, Rectangle { x: 2.4; y: 2.4; width: 7.7; height: 5.9; radius: 0.8; color: win.ink }]
        }
        Row {
            y: win.pad + win.rowHeight
            text: qsTr("Left of Screen")
            action: "Left of Screen"
            symbol: [SmallFrame {}, Rectangle { x: 2.4; y: 2.4; width: 3.3; height: 5.9; radius: 0.8; color: win.ink }]
        }
        Row {
            y: win.pad + 2 * win.rowHeight
            text: qsTr("Right of Screen")
            action: "Right of Screen"
            symbol: [SmallFrame {}, Rectangle { x: 6.8; y: 2.4; width: 3.3; height: 5.9; radius: 0.8; color: win.ink }]
        }
    }
}
