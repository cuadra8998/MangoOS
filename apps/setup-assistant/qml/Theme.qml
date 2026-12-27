// SPDX-License-Identifier: GPL-3.0-or-later
// Setup Assistant's colours and type, measured on macOS 26's setup (points).
pragma Singleton
import QtQuick

QtObject {
    property bool dark: false
    readonly property string font: "Inter"
    // The panel: 818 x 613, corner 28.
    readonly property color panel: dark ? "#1a1a1a" : "#ffffff"
    readonly property color panelEdge: dark ? Qt.rgba(1, 1, 1, 0.10) : Qt.rgba(0, 0, 0, 0.06)
    readonly property color title: dark ? "#ededed" : "#090909"
    readonly property color body: dark ? "#a5a5a5" : "#5d5d5d"
    readonly property color text: dark ? "#e8e8e8" : "#030303"
    readonly property color faint: dark ? "#6f6f6f" : "#b4b4b4"
    readonly property color accent: dark ? "#2f7ff0" : "#0646a0"
    readonly property color iconBlue: "#0a6ef5"
    readonly property color pill: dark ? "#1e1e1e" : "#ffffff"
    readonly property color pillEdge: dark ? Qt.rgba(1, 1, 1, 0.16) : Qt.rgba(0, 0, 0, 0.0)
    readonly property color pillText: dark ? "#f2f2f2" : "#000000"
    readonly property color field: dark ? "#262626" : "#ffffff"
    readonly property color fieldEdge: dark ? Qt.rgba(1, 1, 1, 0.12) : Qt.rgba(0, 0, 0, 0.12)
    readonly property color selection: "#1b55c4"
    // Checked checkboxes and radio buttons (macOS 26: lighter on dark).
    readonly property color control: dark ? "#4194f7" : "#007aff"
    readonly property color listHighlight: dark ? "#3a3a3a" : "#d6d6d6"
    readonly property int titleSize: 17
    readonly property int bodySize: 17
    readonly property int smallSize: 14
    // SF's tracking at 17 pt, which Inter needs to set the same lines.
    readonly property real tracking: -0.4
}
