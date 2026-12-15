// SPDX-License-Identifier: GPL-3.0-or-later
// One network service (a Wi-Fi network, Ethernet, a VPN), as macOS shows it
// from Network: status and Details… at the top, then its addresses, then
// Delete Service… and Make Inactive. Details… edits TCP/IP, DNS and, for
// Wi-Fi, Low Data Mode and the private Wi-Fi address. Backed by nmcli.
import QtQuick
import QtQuick.Controls as QQC2
import QtQuick.Layouts
import org.kde.kirigami as Kirigami

SettingsPage {
    id: page
    property string uuid
    property string device
    property string kind: "ethernet"      // wifi, ethernet, vpn
    title: settings["connection.id"] || device

    property var live: ({})       // nmcli device show
    property var settings: ({})   // nmcli connection show
    property bool active: false
    readonly property var fields: ["connection.id", "connection.autoconnect", "connection.metered", "ipv4.method", "ipv4.addresses", "ipv4.gateway",
                                   "ipv4.dns", "ipv4.ignore-auto-dns", "ipv6.method"].concat(kind === "wifi" ? ["802-11-wireless.cloned-mac-address"] : [])
    function reload() {
        if (uuid)
            host.runAsync("nmcli", ["-t", "-f", fields.join(","), "connection", "show", uuid], (code, out) => {
                const map = {};
                out.split("\n").forEach(l => { const i = l.indexOf(":"); if (i > 0) map[l.slice(0, i)] = l.slice(i + 1).replace(/\\:/g, ":"); });
                settings = map;
            });
        host.runAsync("nmcli", ["-t", "-f", "GENERAL.STATE,GENERAL.HWADDR,GENERAL.CONNECTION,IP4.ADDRESS,IP4.GATEWAY,IP4.DNS,IP4.DOMAIN,IP6.ADDRESS", "device", "show", device || ""], (code, out) => {
            const map = {};
            out.split("\n").forEach(l => {
                const i = l.indexOf(":");
                if (i < 0) return;
                const key = l.slice(0, i).replace(/\[\d+\]$/, ""), value = l.slice(i + 1).replace(/\\:/g, ":");
                map[key] = map[key] ? map[key] + ", " + value : value;
            });
            live = map;
            active = /^100 /.test(map["GENERAL.STATE"] || "") && (!settings["connection.id"] || map["GENERAL.CONNECTION"] === settings["connection.id"]);
        });
    }
    Component.onCompleted: reload()

    function maskFor(prefix) {
        const bits = Number(prefix);
        if (!(bits >= 0 && bits <= 32)) return "";
        const n = bits === 0 ? 0 : (~0 << (32 - bits)) >>> 0;
        return [24, 16, 8, 0].map(s => (n >>> s) & 255).join(".");
    }
    readonly property string address: (live["IP4.ADDRESS"] || "").split(",")[0].trim()
    readonly property string ip: address.split("/")[0]
    readonly property string subnet: maskFor(address.split("/")[1])
    readonly property bool dhcp: (settings["ipv4.method"] || "auto") === "auto"

    // ---- Header: the service and Details… ---------------------------------------------------------
    SettingsGroup {
        SettingsRow {
            label: page.title
            description: page.active ? i18n("Connected") : i18n("Not connected")
            dot: page.active ? "#34c759" : "#ff3b30"
            avatarIcon: page.kind === "wifi" ? "network-wireless-symbolic" : page.kind === "vpn" ? "network-vpn-symbolic" : "network-wired-symbolic"
            separator: false
            QQC2.Button { text: i18n("Details…"); enabled: !!page.uuid; onClicked: details.open() }
        }
    }

    // ---- Addresses ---------------------------------------------------------------------------------
    SettingsGroup {
        visible: page.active
        SettingsRow { label: i18n("IPv4 Configured"); QQC2.Label { text: page.dhcp ? i18n("Using DHCP") : i18n("Manually"); opacity: 0.6 } }
        SettingsRow { label: i18n("IP address"); QQC2.Label { text: page.ip; opacity: 0.6 } }
        SettingsRow { label: i18n("Subnet mask"); QQC2.Label { text: page.subnet; opacity: 0.6 } }
        SettingsRow { label: i18n("Router"); QQC2.Label { text: page.live["IP4.GATEWAY"] || ""; opacity: 0.6 } }
        SettingsRow { label: i18n("DNS Servers"); QQC2.Label { text: page.live["IP4.DNS"] || ""; opacity: 0.6 } }
        SettingsRow { label: i18n("Search Domains"); QQC2.Label { text: page.live["IP4.DOMAIN"] || ""; opacity: 0.6 } }
        SettingsRow {
            label: i18n("IPv6 address")
            QQC2.Label {
                // The global address, as macOS shows it.
                text: (page.live["IP6.ADDRESS"] || "").split(",").map(a => a.trim()).filter(a => a && !a.startsWith("fe80")).map(a => a.split("/")[0])[0] || ""
                opacity: 0.6
                elide: Text.ElideMiddle
                Layout.maximumWidth: 320
            }
        }
        SettingsRow {
            label: i18n("Hardware address")
            separator: false
            QQC2.Label { text: page.live["GENERAL.HWADDR"] || ""; opacity: 0.6 }
        }
    }

    RowLayout {
        Layout.fillWidth: true
        spacing: 8
        QQC2.Button {
            visible: !!page.uuid
            text: page.kind === "wifi" ? i18n("Forget This Network…") : i18n("Delete Service…")
            onClicked: deleteDialog.open()
        }
        QQC2.Button {
            visible: !!page.uuid
            text: page.active ? i18n("Make Inactive") : i18n("Connect")
            onClicked: host.runAsync("nmcli", ["connection", page.active ? "down" : "up", page.uuid], (code, out, err) => {
                if (code !== 0) errorDialog.show(err || out);
                page.reload();
            }, 60000)
        }
        Item { Layout.fillWidth: true }
    }

    Kirigami.PromptDialog {
        id: deleteDialog
        title: page.kind === "wifi" ? i18n("Forget “%1”?", page.title) : i18n("Delete “%1”?", page.title)
        subtitle: i18n("Its settings and any saved password are removed.")
        standardButtons: Kirigami.Dialog.Cancel
        customFooterActions: Kirigami.Action {
            text: page.kind === "wifi" ? i18n("Forget") : i18n("Delete")
            onTriggered: host.runAsync("nmcli", ["connection", "delete", page.uuid], () => { deleteDialog.close(); applicationWindow().goBack(); })
        }
    }
    Kirigami.PromptDialog {
        id: errorDialog
        function show(text) { subtitle = text; open(); }
        title: i18n("Couldn't Make the Change")
        standardButtons: Kirigami.Dialog.Ok
    }

    // ---- Details… -------------------------------------------------------------------------------------
    Kirigami.Dialog {
        id: details
        title: page.title
        padding: 16
        preferredWidth: Kirigami.Units.gridUnit * 30
        standardButtons: Kirigami.Dialog.Cancel | Kirigami.Dialog.Ok
        property int tab: 0
        onOpened: {
            tab = 0;
            methodBox.currentIndex = page.dhcp ? 0 : 1;
            const addr = (page.settings["ipv4.addresses"] || "").split(",")[0].trim();
            ipField.text = addr ? addr.split("/")[0] : page.ip;
            maskField.text = addr ? page.maskFor(addr.split("/")[1]) : page.subnet;
            routerField.text = page.settings["ipv4.gateway"] && page.settings["ipv4.gateway"] !== "--" ? page.settings["ipv4.gateway"] : (page.live["IP4.GATEWAY"] || "");
            const dns = page.settings["ipv4.dns"];
            dnsField.text = dns && dns !== "--" ? dns : "";
            lowData.checked = page.settings["connection.metered"] === "yes";
            const mac = page.settings["802-11-wireless.cloned-mac-address"] || "";
            privateBox.currentIndex = mac === "random" ? 2 : mac === "stable" ? 1 : 0;
            autoJoin.checked = page.settings["connection.autoconnect"] !== "no";
        }
        function prefixFor(mask) {
            return mask.split(".").map(Number).reduce((bits, octet) => bits + (octet >>> 0).toString(2).split("1").length - 1, 0);
        }
        onAccepted: {
            const args = ["connection", "modify", page.uuid];
            if (methodBox.currentIndex === 0)
                args.push("ipv4.method", "auto", "ipv4.addresses", "", "ipv4.gateway", "");
            else
                args.push("ipv4.method", "manual", "ipv4.addresses", ipField.text.trim() + "/" + prefixFor(maskField.text.trim()), "ipv4.gateway", routerField.text.trim());
            const dns = dnsField.text.split(/[\s,]+/).filter(d => d).join(",");
            args.push("ipv4.dns", dns, "ipv4.ignore-auto-dns", dns ? "yes" : "no");
            args.push("connection.metered", lowData.checked ? "yes" : "unknown", "connection.autoconnect", autoJoin.checked ? "yes" : "no");
            if (page.kind === "wifi")
                args.push("802-11-wireless.cloned-mac-address", ["preserve", "stable", "random"][privateBox.currentIndex]);
            host.runAsync("nmcli", args, (code, out, err) => {
                if (code !== 0) { errorDialog.show(err || out); return; }
                // Apply now if it's in use.
                if (page.active) host.runAsync("nmcli", ["connection", "up", page.uuid], () => page.reload(), 60000);
                else page.reload();
            });
        }
        RowLayout {
            spacing: 14
            // macOS's tabs down the side.
            ColumnLayout {
                Layout.alignment: Qt.AlignTop
                Layout.preferredWidth: 120
                spacing: 2
                Repeater {
                    model: [i18n("General"), i18n("TCP/IP"), i18n("DNS")].concat(page.kind === "wifi" ? [i18n("Hardware")] : [])
                    delegate: QQC2.ItemDelegate {
                        required property string modelData
                        required property int index
                        Layout.fillWidth: true
                        text: modelData
                        highlighted: details.tab === index
                        onClicked: details.tab = index
                    }
                }
            }
            StackLayout {
                Layout.fillWidth: true
                currentIndex: details.tab
                SettingsGroup {
                    SettingsRow {
                        label: i18n("Automatically join this network")
                        MacSwitch { id: autoJoin }
                    }
                    SettingsRow {
                        label: i18n("Low Data Mode")
                        description: i18n("Apps and updates use less data on this network (it's treated as metered).")
                        separator: false
                        MacSwitch { id: lowData }
                    }
                }
                SettingsGroup {
                    SettingsRow {
                        label: i18n("Configure IPv4")
                        MacComboBox { id: methodBox; implicitWidth: 160; model: [i18n("Using DHCP"), i18n("Manually")] }
                    }
                    SettingsRow { label: i18n("IP address"); QQC2.TextField { id: ipField; enabled: methodBox.currentIndex === 1; implicitWidth: 160 } }
                    SettingsRow { label: i18n("Subnet mask"); QQC2.TextField { id: maskField; enabled: methodBox.currentIndex === 1; implicitWidth: 160 } }
                    SettingsRow { label: i18n("Router"); separator: false; QQC2.TextField { id: routerField; enabled: methodBox.currentIndex === 1; implicitWidth: 160 } }
                }
                SettingsGroup {
                    SettingsRow {
                        label: i18n("DNS Servers")
                        description: i18n("Leave empty to use the network's. Separate several with commas, e.g. 1.1.1.1, 9.9.9.9")
                        separator: false
                        QQC2.TextField { id: dnsField; implicitWidth: 200; placeholderText: page.live["IP4.DNS"] || "" }
                    }
                }
                SettingsGroup {
                    SettingsRow {
                        label: i18n("Private Wi-Fi address")
                        description: i18n("Using a private address helps reduce tracking of your computer across Wi-Fi networks.")
                        MacComboBox { id: privateBox; implicitWidth: 140; model: [i18n("Off"), i18n("Fixed"), i18n("Rotating")] }
                    }
                    SettingsRow {
                        label: i18n("Wi-Fi address")
                        separator: false
                        QQC2.Label { text: page.live["GENERAL.HWADDR"] || ""; opacity: 0.6 }
                    }
                }
            }
        }
    }
}
