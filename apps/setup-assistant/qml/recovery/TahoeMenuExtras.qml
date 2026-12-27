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
            // Battery glyph: body 25x12, nub 1.5x4.
            Item {
                id: glyph
                width: 27.5
                height: 12
                anchors.verticalCenter: parent.verticalCenter
                readonly property color fg: extras.ink

                Rectangle {
                    id: body
                    width: 25
                    height: 12
                    radius: 3.5
                    color: "transparent"
                    border.width: 1
                    border.color: Qt.rgba(glyph.fg.r, glyph.fg.g, glyph.fg.b, 0.45)
                    antialiasing: true

                    // The charge and, while on power, the bolt, as macOS draws
                    // them: the bolt is cut out of the fill with a thin gap
                    // around it, so it reads at any level, full included.
                    Canvas {
                        id: charge
                        anchors.fill: parent
                        readonly property color fill: extras.low ? "#ff453a" : glyph.fg
                        readonly property color boltColor: glyph.fg
                        readonly property int level: extras.level
                        readonly property bool bolt: power.pluggedIn
                        onFillChanged: requestPaint()
                        onBoltColorChanged: requestPaint()
                        onLevelChanged: requestPaint()
                        onBoltChanged: requestPaint()
                        onPaint: {
                            const ctx = getContext("2d");
                            ctx.reset();
                            const w = Math.max(level > 0 ? 2 : 0, (width - 4) * level / 100);
                            if (w > 0) {
                                ctx.fillStyle = fill;
                                ctx.beginPath();
                                ctx.roundedRect(2, 2, w, height - 4, 1.8, 1.8);
                                ctx.fill();
                            }
                            if (!bolt) return;
                            // A bolt 8 wide and 11 tall, centred in the body.
                            const ox = (width - 8) / 2, oy = (height - 11) / 2;
                            ctx.beginPath();
                            ctx.moveTo(ox + 4.9, oy + 0.0);
                            ctx.lineTo(ox + 0.4, oy + 6.2);
                            ctx.lineTo(ox + 3.6, oy + 6.2);
                            ctx.lineTo(ox + 2.9, oy + 11.0);
                            ctx.lineTo(ox + 7.6, oy + 4.6);
                            ctx.lineTo(ox + 4.4, oy + 4.6);
                            ctx.closePath();
                            ctx.lineJoin = "round";
                            // The gap: clear the fill around the bolt...
                            ctx.globalCompositeOperation = "destination-out";
                            ctx.lineWidth = 2.4;
                            ctx.strokeStyle = "black";
                            ctx.stroke();
                            ctx.fillStyle = "black";
                            ctx.fill();
                            // ...then the bolt itself.
                            ctx.globalCompositeOperation = "source-over";
                            ctx.fillStyle = boltColor;
                            ctx.fill();
                        }
                    }
                }
                Rectangle {
                    x: body.width + 1
                    width: 1.5
                    height: 4
                    radius: 0.75
                    anchors.verticalCenter: body.verticalCenter
                    color: Qt.rgba(glyph.fg.r, glyph.fg.g, glyph.fg.b, 0.45)
                }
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
