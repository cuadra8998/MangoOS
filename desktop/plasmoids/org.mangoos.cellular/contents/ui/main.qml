// SPDX-License-Identifier: GPL-3.0-or-later
// MangoOS: cellular signal bars in the menu bar, just left of Wi-Fi. Only
// on a computer with a mobile broadband modem (a cellular connection
// NetworkManager knows); otherwise it takes no room at all.
//
// A menu bar item like Tahoe's others (its PanelButton: the same 30 wide
// button and spacing as Wi-Fi, the hover and pressed capsule), and like
// them it opens a menu (CellularView.qml): Cellular Data on or off, the
// connections (APN profiles) to use, and Cellular Settings… (System
// Settings > Network > WWAN, for APNs, roaming and the SIM).
//
// The bars, measured on iOS 26's status bar and scaled to the menu bar's
// Wi-Fi glyph: four bars 3.4 wide, 2.1 apart, 4.9 / 7.4 / 9.9 / 12.6 tall,
// round ends; bars above the signal at 22% of the ink.
import QtQuick
import QtQuick.Layouts
import org.kde.plasma.plasmoid
import org.kde.plasma.core as PlasmaCore
import org.kde.plasma.networkmanagement as Network
import "../../../org.kde.mac-tahoe-liquid-kde.controlcenter/contents/ui" as Controls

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

    preferredRepresentation: fullRepresentation
    compactRepresentation: null
    fullRepresentation: Controls.PanelButton {
        id: button
        wallpaperTint: Plasmoid.location === PlasmaCore.Types.TopEdge
        label: i18n("Cellular")
        shown: root.present
        selected: popup.visible
        onClicked: popup.togglePrepared()
        Accessible.description: !root.link ? "" : root.link.up ? i18n("%1 of 4 bars", root.bars) : i18n("Not connected")
        glyph: Item {
            readonly property real barW: 3.4
            readonly property real gap: 2.1
            readonly property var heights: [4.9, 7.4, 9.9, 12.6]
            width: 4 * barW + 3 * gap
            height: heights[3]
            Repeater {
                model: 4
                Rectangle {
                    required property int index
                    x: index * (parent.barW + parent.gap)
                    width: parent.barW
                    height: parent.heights[index]
                    y: parent.height - height
                    radius: Math.min(width / 2, 1.3)
                    antialiasing: true
                    color: index < root.bars ? button.glyphColor
                        : Qt.rgba(button.glyphColor.r, button.glyphColor.g, button.glyphColor.b, 0.22)
                }
            }
        }
    }
    Connections { target: Plasmoid; function onActivated() { popup.togglePrepared(); } }
    Controls.ControlDialog {
        id: popup
        fixedForeground: "white"
        title: "mttkde-cellular"
        visible: false
        visualParent: root
        location: PlasmaCore.Types.Floating
        surfaces: menu.surfaces
        mainItem: Controls.StatusMenuPopup { id: menu; source: Qt.resolvedUrl("CellularView.qml"); width: implicitWidth; height: implicitHeight }
        onVisibleChanged: if (visible) { requestActivate(); menu.forceActiveFocus(); }
    }
}
