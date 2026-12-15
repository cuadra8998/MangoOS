// SPDX-License-Identifier: GPL-3.0-or-later
// VPN, as on macOS Tahoe: the explanation, Add VPN Configuration…, then
// each VPN with its status, an on/off switch and ⓘ. Backed by
// NetworkManager: WireGuard and OpenVPN configurations are imported from
// the file your VPN provider gives you.
import QtQuick
import QtQuick.Controls as QQC2
import QtQuick.Dialogs
import QtQuick.Layouts
import org.kde.kirigami as Kirigami

SettingsPage {
    id: page
    title: i18n("VPN")

    property var vpns: []     // [{ name, uuid, type, active, device }]
    function reload() {
        host.runAsync("nmcli", ["-t", "-f", "NAME,UUID,TYPE,ACTIVE,DEVICE", "connection", "show"], (code, out) => {
            vpns = out.split("\n").filter(l => l).map(l => {
                const f = l.replace(/\\:/g, "\u0001").split(":").map(x => x.replace(/\u0001/g, ":"));
                return { name: f[0], uuid: f[1], type: f[2], active: f[3] === "yes", device: f[4] };
            }).filter(c => c.type === "vpn" || c.type === "wireguard");
        });
    }
    Component.onCompleted: reload()
    onVisibleChanged: if (visible) reload()
    Timer { interval: 4000; repeat: true; running: page.visible; onTriggered: page.reload() }
    property string busyUuid: ""

    QQC2.Label {
        Layout.fillWidth: true
        Layout.topMargin: 10
        Layout.leftMargin: 4
        wrapMode: Text.Wrap
        text: i18n("VPN (Virtual Private Network) configurations allow you to connect to other networks securely over the Internet.")
    }
    RowLayout {
        Layout.fillWidth: true
        Item { Layout.fillWidth: true }
        QQC2.Button {
            text: i18n("Add VPN Configuration…")
            onClicked: addMenu.popup(this, 0, height)
            QQC2.Menu {
                id: addMenu
                QQC2.MenuItem { text: i18n("WireGuard (from a .conf file)…"); onTriggered: { importDialog.vpnType = "wireguard"; importDialog.open(); } }
                QQC2.MenuItem { text: i18n("OpenVPN (from a .ovpn file)…"); onTriggered: { importDialog.vpnType = "openvpn"; importDialog.open(); } }
            }
        }
    }

    SettingsGroup {
        visible: page.vpns.length > 0
        Repeater {
            model: page.vpns
            delegate: SettingsRow {
                required property var modelData
                required property int index
                separator: index < page.vpns.length - 1
                label: modelData.name
                description: page.busyUuid === modelData.uuid ? i18n("Connecting…") : modelData.active ? i18n("Connected") : i18n("Disconnected")
                dot: page.busyUuid === modelData.uuid ? "#ffcc00" : modelData.active ? "#34c759" : "#ff3b30"
                avatarIcon: "network-vpn-symbolic"
                RowLayout {
                    spacing: 8
                    MacSwitch {
                        checked: modelData.active
                        enabled: page.busyUuid === ""
                        onToggled: {
                            page.busyUuid = modelData.uuid;
                            host.runAsync("nmcli", ["connection", checked ? "up" : "down", modelData.uuid], (code, out, err) => {
                                page.busyUuid = "";
                                if (code !== 0) { errorDialog.subtitle = err || out; errorDialog.open(); }
                                page.reload();
                            }, 90000);
                        }
                    }
                    QQC2.ToolButton {
                        icon.name: "info-symbolic"
                        display: QQC2.AbstractButton.IconOnly
                        onClicked: applicationWindow().openSubpage("NetworkServicePage.qml", modelData.name,
                            { uuid: modelData.uuid, device: modelData.device, kind: "vpn" })
                    }
                }
            }
        }
    }
    QQC2.Label {
        visible: page.vpns.length === 0
        Layout.fillWidth: true
        Layout.topMargin: 20
        horizontalAlignment: Text.AlignHCenter
        opacity: 0.55
        text: i18n("No VPN configurations")
    }

    FileDialog {
        id: importDialog
        property string vpnType: "wireguard"
        title: vpnType === "wireguard" ? i18n("Choose a WireGuard Configuration") : i18n("Choose an OpenVPN Configuration")
        nameFilters: vpnType === "wireguard" ? [i18n("WireGuard configuration (*.conf)")] : [i18n("OpenVPN configuration (*.ovpn *.conf)")]
        onAccepted: host.runAsync("nmcli", ["connection", "import", "type", vpnType, "file", decodeURIComponent(String(selectedFile).replace("file://", ""))],
            (code, out, err) => { if (code !== 0) { errorDialog.subtitle = err || out; errorDialog.open(); } page.reload(); })
    }
    Kirigami.PromptDialog {
        id: errorDialog
        title: i18n("VPN Problem")
        standardButtons: Kirigami.Dialog.Ok
    }
}
