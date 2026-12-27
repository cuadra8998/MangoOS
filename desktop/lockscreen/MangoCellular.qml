// SPDX-License-Identifier: GPL-3.0-or-later
// MangoOS's cellular signal bars, as the menu bar draws them (its
// org.mangoos.cellular widget: iOS 26's status bar, scaled to the menu bar's
// Wi-Fi glyph), for the screens outside the desktop: the lock and login
// screens, Setup and Recovery. Only on a computer with a mobile broadband
// modem; otherwise it takes no room at all. Load it with a Loader: without
// the network module, only this goes missing.
// k scales it: 1 is the menu bar's size (four bars 3.4 wide, 2.1 apart,
// 4.9 / 7.4 / 9.9 / 12.6 tall; bars above the signal at 22% of the ink).
import QtQuick
import org.kde.plasma.networkmanagement as Network

Item {
    id: cell
    property real k: 1
    property color ink: "white"

    Network.NetworkModel { id: links }
    Instantiator {
        id: cellular
        model: links
        delegate: QtObject {
            required property var model
            readonly property bool gsm: model.Type === Network.Enums.Gsm || model.Type === Network.Enums.Cdma
            readonly property bool up: model.ConnectionState === Network.Enums.Activated
            readonly property int signal: model.Signal || 0
        }
    }
    // The modem's connection: an active one first, else any.
    readonly property var link: {
        let any = null;
        for (let i = 0; i < cellular.count; ++i) {
            const c = cellular.objectAt(i);
            if (!c || !c.gsm) continue;
            if (c.up) return c;
            if (!any) any = c;
        }
        return any;
    }
    readonly property bool present: link !== null
    // 0-4 bars, as iOS: none while not connected.
    readonly property int bars: !link || !link.up ? 0
        : link.signal <= 0 ? 0 : Math.min(4, Math.ceil(link.signal / 25))

    readonly property real barW: 3.4 * k
    readonly property real gap: 2.1 * k
    readonly property var heights: [4.9 * k, 7.4 * k, 9.9 * k, 12.6 * k]
    visible: present
    implicitWidth: present ? 4 * barW + 3 * gap : 0
    implicitHeight: heights[3]
    width: implicitWidth
    height: implicitHeight

    Accessible.role: Accessible.Indicator
    Accessible.name: !link ? "" : link.up ? qsTr("Cellular — %1 of 4 bars").arg(bars) : qsTr("Cellular — not connected")

    Repeater {
        model: 4
        Rectangle {
            required property int index
            x: index * (cell.barW + cell.gap)
            width: cell.barW
            height: cell.heights[index]
            y: cell.height - height
            radius: Math.min(width / 2, 1.3 * cell.k)
            antialiasing: true
            color: index < cell.bars ? cell.ink : Qt.rgba(cell.ink.r, cell.ink.g, cell.ink.b, 0.22)
        }
    }
}
