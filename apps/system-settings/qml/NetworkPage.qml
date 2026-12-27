// SPDX-License-Identifier: GPL-3.0-or-later
// Network, as on macOS Tahoe: the services in use (Wi-Fi, Ethernet, WWAN), VPN
// and Firewall, then Other Services (adapters that aren't connected), with
// a status dot each: green connected, yellow on but not connected, red not
// connected, grey inactive. Backed by NetworkManager (nmcli) and firewalld.
// A WWAN card (mobile broadband) gets a WWAN row whenever one is detected
// (ModemManager or the kernel), even before NetworkManager has a device or
// a profile for it; it opens WwanPage (APN profiles, roaming, SIM...).
// Left out from the ⋯ menu: Set Service Order, Virtual Interfaces and
// Locations (NetworkManager has no equivalents to switch between).
import QtQuick
import QtQuick.Controls as QQC2
import QtQuick.Layouts
import org.kde.kirigami as Kirigami

SettingsPage {
    id: page
    title: i18n("Network")

    property var services: []      // [{ device, type, state, connection, uuid }]
    property bool firewallOn: false
    property int vpnCount: 0
    property int vpnActive: 0
    property bool wwanCard: false   // ModemManager or the kernel's WWAN subsystem sees a card
    function reload() {
        host.runAsync("sh", ["-c", "mmcli -L 2>/dev/null | grep -q /Modem/ || ls /sys/class/wwan/ 2>/dev/null | grep -q ."], code => wwanCard = code === 0);
        host.runAsync("nmcli", ["-t", "-f", "DEVICE,TYPE,STATE,CONNECTION", "device"], (code, out) => {
            host.runAsync("nmcli", ["-t", "-f", "UUID,TYPE,DEVICE,ACTIVE", "connection", "show"], (c2, conns) => {
                const saved = conns.split("\n").filter(l => l).map(l => l.split(":"));
                vpnCount = saved.filter(f => f[1] === "vpn" || f[1] === "wireguard").length;
                vpnActive = saved.filter(f => (f[1] === "vpn" || f[1] === "wireguard") && f[3] === "yes").length;
                services = out.split("\n").filter(l => l).map(l => {
                    const f = l.replace(/\\:/g, "\u0001").split(":").map(x => x.replace(/\u0001/g, ":"));
                    const active = saved.find(s => s[2] === f[0] && s[3] === "yes");
                    // A saved connection for an adapter that isn't connected (Ethernet).
                    const any = active || saved.find(s => s[2] === f[0]) || saved.find(s => f[1] === "ethernet" && s[1] === "802-3-ethernet");
                    return { device: f[0], type: f[1], state: f[2], connection: f[3], uuid: any ? any[0] : "" };
                }).filter(s => ["wifi", "ethernet", "bridge", "bond", "vlan", "gsm", "modem", "bt", "tun"].includes(s.type));
                // One WWAN row: NetworkManager's modem device, or the card alone.
                const modems = services.filter(s => s.type === "gsm" || s.type === "modem");
                services = services.filter(s => s.type !== "gsm" && s.type !== "modem")
                    .concat(modems.length ? [modems.find(s => s.state.startsWith("connected")) || modems[0]]
                          : wwanCard ? [{ device: "", type: "gsm", state: "disconnected", connection: "", uuid: "" }] : []);
            });
        });
        host.runAsync("systemctl", ["is-active", "firewalld"], (code, out) => firewallOn = out.trim() === "active");
    }
    Component.onCompleted: reload()
    onVisibleChanged: if (visible) reload()
    Timer { interval: 5000; repeat: true; running: page.visible; onTriggered: page.reload() }

    readonly property var inUse: services.filter(s => s.state.startsWith("connected"))
    readonly property var otherServices: services.filter(s => !s.state.startsWith("connected"))
    function serviceName(s) {
        return s.type === "wifi" ? i18n("Wi-Fi") : s.type === "ethernet" ? i18n("Ethernet") + (services.filter(x => x.type === "ethernet").length > 1 ? " (" + s.device + ")" : "")
             : s.type === "bt" ? i18n("Bluetooth PAN") : s.type === "gsm" || s.type === "modem" ? i18n("WWAN") : s.device;
    }
    function serviceIcon(s) {
        return s.type === "wifi" ? "network-wireless-symbolic" : s.type === "bt" ? "network-bluetooth-symbolic"
             : s.type === "gsm" || s.type === "modem" ? "network-mobile-100-symbolic" : "network-wired-symbolic";
    }
    function status(s) {
        if (s.state.startsWith("connected")) return { text: i18n("Connected"), dot: "#34c759" };
        if (s.state.startsWith("connecting")) return { text: i18n("Connecting…"), dot: "#ffcc00" };
        if (s.state === "unavailable" || s.state === "unmanaged") return { text: i18n("Inactive"), dot: "#8e8e93" };
        return { text: i18n("Not connected"), dot: "#ff3b30" };
    }
    function open(s) {
        if (s.type === "wifi") applicationWindow().openPage("wifi");
        else if (s.type === "gsm" || s.type === "modem") applicationWindow().openSubpage("WwanPage.qml", i18n("WWAN"), {});
        else applicationWindow().openSubpage("NetworkServicePage.qml", serviceName(s), { uuid: s.uuid, device: s.device, kind: "ethernet" });
    }

    component ServiceRow: QQC2.ItemDelegate {
        id: row
        property string name
        property string iconName
        property string statusText
        property color dot
        property bool last: false
        signal opened()
        Layout.fillWidth: true
        implicitHeight: 52
        leftPadding: 12; rightPadding: 12
        onClicked: opened()
        background: Rectangle {
            color: Kirigami.Theme.textColor
            opacity: row.down ? 0.10 : row.hovered ? 0.05 : 0
            Rectangle {
                visible: !row.last
                anchors.bottom: parent.bottom
                anchors.left: parent.left; anchors.leftMargin: 52
                anchors.right: parent.right; anchors.rightMargin: 12
                height: 1
                color: Qt.rgba(0.5, 0.5, 0.5, 0.18)
            }
        }
        contentItem: RowLayout {
            spacing: 12
            Rectangle {
                implicitWidth: 30; implicitHeight: 30; radius: 8
                color: row.iconName === "security-high-symbolic" ? "#ff9500" : row.iconName.indexOf("wired") >= 0 ? "#8e8e93" : "#0a84ff"
                Kirigami.Icon { anchors.centerIn: parent; width: 18; height: 18; source: row.iconName; isMask: true; color: "white" }
            }
            ColumnLayout {
                Layout.fillWidth: true
                spacing: 1
                QQC2.Label { text: row.name; Layout.fillWidth: true; elide: Text.ElideRight }
                RowLayout {
                    spacing: 5
                    Rectangle { width: 7; height: 7; radius: 3.5; color: row.dot }
                    QQC2.Label { text: row.statusText; opacity: 0.55; font.pointSize: Kirigami.Theme.smallFont.pointSize }
                }
            }
            Kirigami.Icon { implicitWidth: 14; implicitHeight: 14; source: "go-next-symbolic"; opacity: 0.45 }
        }
    }

    // ---- In use, VPN and Firewall -------------------------------------------------------------------------
    SettingsGroup {
        visible: page.inUse.length > 0
        Repeater {
            model: page.inUse
            delegate: ServiceRow {
                required property var modelData
                required property int index
                last: index === page.inUse.length - 1
                name: page.serviceName(modelData)
                iconName: page.serviceIcon(modelData)
                statusText: page.status(modelData).text
                dot: page.status(modelData).dot
                onOpened: page.open(modelData)
            }
        }
    }
    SettingsGroup {
        ServiceRow {
            visible: page.vpnCount > 0
            name: i18n("VPN")
            iconName: "network-vpn-symbolic"
            statusText: page.vpnActive > 0 ? i18n("Connected") : i18n("Inactive")
            dot: page.vpnActive > 0 ? "#34c759" : "#8e8e93"
            onOpened: applicationWindow().openPage("vpn")
        }
        ServiceRow {
            last: true
            name: i18n("Firewall")
            iconName: "security-high-symbolic"
            statusText: page.firewallOn ? i18n("Active") : i18n("Inactive")
            dot: page.firewallOn ? "#34c759" : "#8e8e93"
            onOpened: applicationWindow().openSubpage("FirewallPage.qml", i18n("Firewall"))
        }
    }

    // ---- Other Services ----------------------------------------------------------------------------------
    SettingsGroup {
        visible: page.otherServices.length > 0
        title: i18n("Other Services")
        Repeater {
            model: page.otherServices
            delegate: ServiceRow {
                required property var modelData
                required property int index
                last: index === page.otherServices.length - 1
                name: page.serviceName(modelData)
                iconName: page.serviceIcon(modelData)
                statusText: page.status(modelData).text
                dot: page.status(modelData).dot
                onOpened: page.open(modelData)
            }
        }
    }

    RowLayout {
        Layout.fillWidth: true
        Item { Layout.fillWidth: true }
        QQC2.Button {
            icon.name: "overflow-menu"
            text: "⌄"
            onClicked: moreMenu.popup(this, 0, height)
            QQC2.Menu {
                id: moreMenu
                QQC2.MenuItem { text: i18n("Add VPN Configuration…"); onTriggered: applicationWindow().openPage("vpn") }
            }
        }
    }
}
