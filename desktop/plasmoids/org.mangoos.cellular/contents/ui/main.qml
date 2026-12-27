// SPDX-License-Identifier: GPL-3.0-or-later
// MangoOS: cellular signal bars in the menu bar, just left of Wi-Fi, as
// iOS 26's status bar shows them. Only on a computer with a mobile broadband
// modem (a cellular connection NetworkManager knows); otherwise it takes no
// room at all.
//
// Measured on iOS 26's status bar, scaled to the menu bar's Wi-Fi glyph:
// four bars 3.4 wide, 2.1 apart, 4.9 / 7.4 / 9.9 / 12.6 tall, round ends,
// bottoms level with Wi-Fi's; bars above the signal at 22% of the ink; 7.8
// between the last bar and the Wi-Fi glyph.
import QtQuick
import QtQuick.Layouts
import org.kde.plasma.plasmoid
import org.kde.plasma.core as PlasmaCore
import org.kde.plasma.networkmanagement as Network
import org.kde.mac.tahoe.launcher as Native
import org.kde.kirigami as Kirigami

PlasmoidItem {
    id: root
    Plasmoid.backgroundHints: PlasmaCore.Types.NoBackground
    Plasmoid.title: i18n("Cellular")

    Network.NetworkModel { id: links }
    Instantiator {
        id: cellular
        model: links
        delegate: QtObject {
            required property var model
            readonly property bool gsm: model.Type === Network.Enums.Gsm || model.Type === Network.Enums.Cdma
            readonly property bool up: model.ConnectionState === Network.Enums.Activated
            readonly property int signal: model.Signal || 0
            readonly property string name: model.ItemUniqueName || model.Name || ""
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

    toolTipMainText: i18n("Cellular")
    toolTipSubText: !link ? "" : link.up ? i18n("%1 — %2 of 4 bars", link.name, bars) : i18n("Not connected")

    preferredRepresentation: fullRepresentation
    compactRepresentation: null
    fullRepresentation: Item {
        id: item
        readonly property real barW: 3.4
        readonly property real gap: 2.1
        readonly property var heights: [4.9, 7.4, 9.9, 12.6]
        readonly property real groupW: 4 * barW + 3 * gap
        // Wi-Fi's glyph is centred in its 30 wide button (7 each side) and
        // the bar puts 6 between items: the bars overhang this item's right
        // edge so 7.8 is left between them and Wi-Fi's glyph.
        readonly property real lead: 7
        readonly property real overhang: 6 + 7 - 7.8
        property real reveal: root.present && !Plasmoid.configuration.mangoosHidden ? 1 : 0
        Behavior on reveal { SpringAnimation { spring: 4.5; damping: 0.3; epsilon: 0.005 } }
        visible: reveal > 0.01
        opacity: Math.min(1, reveal)
        implicitWidth: Math.max(0, lead + groupW - overhang) * Math.max(0, reveal)
        implicitHeight: 24
        Layout.minimumWidth: implicitWidth
        Layout.preferredWidth: implicitWidth
        Layout.maximumWidth: implicitWidth
        Layout.fillHeight: true

        Accessible.name: root.toolTipSubText || i18n("Cellular")
        Accessible.role: Accessible.Indicator

        Native.WallpaperInk {
            id: ink
            item: item
            base: Kirigami.Theme.textColor
            active: Plasmoid.location === PlasmaCore.Types.TopEdge
        }

        Repeater {
            model: 4
            Rectangle {
                required property int index
                x: item.lead + index * (item.barW + item.gap)
                width: item.barW
                height: item.heights[index]
                y: (item.height + item.heights[3]) / 2 - height
                radius: Math.min(width / 2, 1.3)
                antialiasing: true
                color: index < root.bars ? ink.foreground
                    : Qt.rgba(ink.foreground.r, ink.foreground.g, ink.foreground.b, 0.22)
            }
        }
    }
}
