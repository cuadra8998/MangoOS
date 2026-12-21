// SPDX-License-Identifier: GPL-3.0-or-later
// A macOS 26 menu: compact, rounded and translucent. Drawn inside Finder's
// window: separate popup windows can't be placed at the pointer here.
import QtQuick
import QtQuick.Controls as QQC2
import QtQuick.Templates as T
import QtQuick.Window

QQC2.Menu {
    id: menu
    popupType: T.Popup.Item
    padding: 4
    overlap: 4
    cascade: true
    delegate: FinderMenuItem {}
    // macOS 26's menu glass (measured from a recording): a near-black tint
    // at about half strength over the strongest blur (About This Computer's),
    // so the wallpaper's colour shows through; a 22% white rim; 10-point
    // corners.
    background: Rectangle {
        readonly property var hostWindow: Window.window
        implicitWidth: 230
        radius: 10
        color: Ink.dark ? Qt.rgba(0.08, 0.08, 0.09, 0.5) : Qt.rgba(0.97, 0.97, 0.98, 0.6)
        border.width: 1
        border.color: Ink.dark ? Qt.rgba(1, 1, 1, 0.22) : Qt.rgba(0, 0, 0, 0.12)
        antialiasing: true
        onWidthChanged: MenuGlass.moved()
        onHeightChanged: MenuGlass.moved()
    }
    onOpened: MenuGlass.add(menu)
    onClosed: MenuGlass.remove(menu)
    onXChanged: MenuGlass.moved()
    onYChanged: MenuGlass.moved()
    Component.onDestruction: MenuGlass.remove(menu)
}
