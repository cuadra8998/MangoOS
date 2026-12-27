// COPYRIGHT AND PROVENANCE NOTICE
// Canonical source: https://github.com/lestercorderomurillo/macos-tahoe-liquid-kde
// STRIPPING REQUIRED NOTICES FROM DISTRIBUTED COPIES WILL VIOLATE THE LICENSE.
// A REWRITE BASED ON THIS IMPLEMENTATION STILL DRAWS ON TAHOE. CREDIT THE SOURCE.
//
// SPDX-License-Identifier: GPL-3.0-or-later
// Recovery's Wi-Fi and battery menu bar items, copied from Tahoe Liquid KDE's
// own (its wifi and battery applets, PanelButton and PanelCapsule), with the
// Plasmoid parts taken out so they run in Recovery's window: the menu bar is
// always dark, so the ink is white. Each opens Tahoe's own menu (WifiView,
// BatteryView) on Tahoe's glass, under its icon.
// Modified for MangoOS Recovery, 2026-12-26.
// MangoOS 2026-12-27: the battery is the menu bar's new one, and cellular
// bars sit left of Wi-Fi on computers with a modem (../MangoBattery.qml,
// ../MangoCellular.qml, shared with the lock screen).
import QtQuick
import QtQuick.Window
import org.kde.kirigami as Kirigami
import org.kde.plasma.networkmanagement as Network
import org.kde.plasma.private.battery as Power
import org.kde.mac.tahoe.launcher as Native
import "file:///usr/share/plasma/plasmoids/org.kde.mac-tahoe-liquid-kde.controlcenter/contents/ui" as Controls
import "file:///usr/share/plasma/plasmoids/org.kde.mac-tahoe-liquid-kde.controlcenter/contents/ui/ControlStyle.js" as Style

Row {
    id: extras
    readonly property string tahoe: "file:///usr/share/plasma/plasmoids/org.kde.mac-tahoe-liquid-kde.controlcenter/contents/ui"
    readonly property color ink: "white"
    function closeAll() { wifiMenu.close(); batteryMenu.close(); }
    function open(name) { if (name === "wifi") wifiMenu.toggle(); else if (name === "battery") batteryMenu.toggle(); }
    height: 24

    // ---- Wi-Fi (the wifi applet: PanelButton with its symbol) ----
    Network.EnabledConnections { id: network }
    Network.ConnectionIcon { id: connection }
    Network.NetworkModel { id: links }
    Instantiator {
        id: activeLinks
        model: links
        delegate: QtObject {
            required property var model
            readonly property bool up: model.ConnectionState === Network.Enums.Activated
            readonly property bool wifi: model.Type === Network.Enums.Wireless
            readonly property bool wired: model.Type === Network.Enums.Wired
        }
    }
    // A joined Wi-Fi network wins, as the macOS menu bar shows Wi-Fi whenever
    // it is in use. Otherwise an active cable shows the Ethernet glyph, so a
    // wired desktop does not read as offline.
    readonly property string link: {
        let wired = false;
        for (let i = 0; i < activeLinks.count; ++i) {
            const item = activeLinks.objectAt(i);
            if (!item || !item.up) continue;
            if (item.wifi) return "wifi";
            if (item.wired) wired = true;
        }
        return wired ? "wired" : "";
    }
    // ---- Cellular bars (the menu bar's, ../MangoCellular.qml): only with a
    // modem, 7.8 from the Wi-Fi glyph as in the menu bar ----
    Item {
        id: cellularItem
        readonly property real glyphInset: (Style.panelButtonWidth - Math.min(Style.panelButtonWidth, extras.height, 18.67)) / 2
        visible: !!cellularGlyph.item && cellularGlyph.item.present
        width: visible ? 7 + cellularGlyph.width + 7.8 - glyphInset : 0
        height: extras.height
        Loader {
            id: cellularGlyph
            x: 7
            anchors.verticalCenter: parent.verticalCenter
            source: "../MangoCellular.qml"
            onLoaded: item.ink = Qt.binding(() => extras.ink)
        }
    }
    Item {
        id: wifiButton
        width: Style.panelButtonWidth
        height: extras.height
        readonly property string symbol: extras.link === "wired" ? "network-wired-symbolic"
            : extras.link === "wifi" && connection.connectionIcon.indexOf("wireless") >= 0 ? connection.connectionIcon
            : extras.link === "wifi" || network.wirelessEnabled ? "network-wireless" : "network-wireless-offline"
        // Wi-Fi on but not joined: macOS draws the glyph without its fill.
        readonly property real symbolOpacity: extras.link === "" && network.wirelessEnabled ? 0.4 : 1
        Controls.PanelCapsule {
            pressed: wifiArea.pressed
            visible: pressed || wifiArea.containsMouse || wifiMenu.visible
        }
        Kirigami.Icon {
            anchors.centerIn: parent
            width: Math.min(Style.panelButtonWidth, parent.height, 18.67)
            roundToIconSize: false
            height: width
            source: Style.symbol(wifiButton.symbol)
            isMask: true
            color: extras.ink
            opacity: wifiButton.symbolOpacity
        }
        MouseArea {
            id: wifiArea
            anchors.fill: parent
            hoverEnabled: true
            onClicked: wifiMenu.toggle()
        }
    }

    // ---- Battery (the battery applet's glyph) ----
    Power.BatteryControlModel { id: power }
    readonly property int level: Math.max(0, Math.min(100, Math.round(power.percent)))
    readonly property bool low: level <= 10 && !power.pluggedIn
    Item {
        id: batteryButton
        visible: power.hasInternalBatteries
        implicitWidth: row.implicitWidth + 12
        width: implicitWidth
        height: extras.height
        Controls.PanelCapsule {
            pressed: batteryArea.pressed
            visible: pressed || batteryArea.containsMouse || batteryMenu.visible
        }
        Row {
            id: row
            anchors.centerIn: parent
            spacing: 5
            // The menu bar's battery (../MangoBattery.qml).
            Loader {
                anchors.verticalCenter: parent.verticalCenter
                source: "../MangoBattery.qml"
                onLoaded: item.ink = Qt.binding(() => extras.ink)
            }
        }
        MouseArea {
            id: batteryArea
            anchors.fill: parent
            hoverEnabled: true
            onClicked: batteryMenu.toggle()
        }
    }

    // ---- The menus: Tahoe's views on Tahoe's glass ----
    // A popup of Recovery's window (no Plasma panel here to open them), with
    // what Tahoe's ControlDialog gives its views: white ink and the glass.
    component StatusMenu: Window {
        id: menuWindow
        property Item button
        property alias source: view.source
        property alias panelHighlight: view.panelHighlight
        transientParent: extras.Window.window
        flags: Qt.Popup | Qt.FramelessWindowHint | Qt.NoDropShadowWindowHint
        color: "transparent"
        width: view.width; height: view.height
        // Under its icon, as Tahoe's panel opens it, and inside the screen:
        // worked out as it opens (the menu bar is laid out by then).
        function toggle() {
            if (visible) { close(); return; }
            const w = extras.Window.window;
            const p = button.mapToItem(null, button.width / 2, 0);
            x = w.x + Math.min(w.width - width, Math.max(0, p.x - width / 2));
            y = w.y + extras.height - 4;
            const item = loadedView(view);
            if (item) loaded(item);
            // One menu open at a time: the other one closes (Tahoe's own
            // rule for its menu bar panels).
            glass.claimPanelPopup();
            show();
        }
        property color fixedForeground: "white"
        readonly property bool adaptiveForeground: false
        property var glass: Native.ControlGlass { window: menuWindow; surfaces: view.surfaces }
        function foregroundFor(item, base) { return fixedForeground; }
        // What Recovery hasn't got (System Settings, power profiles) comes
        // out of the menu once it has loaded: see the two menus below.
        signal loaded(Item item)
        // The loaded view: the Loader's item, inside Tahoe's surface.
        function loadedView(item) {
            for (const child of item.children) {
                if (child instanceof Loader && child.item) return child.item;
                const found = loadedView(child);
                if (found) return found;
            }
            return null;
        }
        Controls.StatusMenuPopup {
            id: view
            width: implicitWidth; height: implicitHeight
        }
    }
    StatusMenu {
        id: wifiMenu
        // The title is how Tahoe's glass knows its material.
        title: "mttkde-wifi"
        button: wifiButton
        source: Qt.resolvedUrl(extras.tahoe + "/WifiView.qml")
        // No Wi-Fi Settings… in Recovery (there's no System Settings): its
        // row and the divider over it go. (MangoOS Recovery, 2026-12-26.)
        onLoaded: item => {
            const rows = item.children;
            for (let i = 0; i < rows.length; ++i) {
                if (rows[i].module === "kcm_networkmanagement") {
                    rows[i].visible = false;
                    if (i > 0) rows[i - 1].visible = false;
                }
            }
        }
    }
    StatusMenu {
        id: batteryMenu
        title: "mttkde-battery"
        button: batteryButton
        panelHighlight: false
        source: Qt.resolvedUrl(extras.tahoe + "/BatteryView.qml")
        // No energy modes, Battery Settings… or Energy Information… in
        // Recovery: Tahoe's settingsPage leaves exactly those out of this
        // menu (in BatteryView it changes nothing else). (MangoOS Recovery,
        // 2026-12-26.)
        onLoaded: item => item.settingsPage = true
    }
}
