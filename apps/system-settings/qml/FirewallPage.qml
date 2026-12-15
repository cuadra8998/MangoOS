// SPDX-License-Identifier: GPL-3.0-or-later
// Firewall (Network > Firewall), as on macOS: the switch, then Options:
// block all incoming connections, stealth mode, and the services allowed
// in. Backed by firewalld; changes ask for an administrator's password.
import QtQuick
import QtQuick.Controls as QQC2
import QtQuick.Layouts
import org.kde.kirigami as Kirigami

SettingsPage {
    id: page
    title: i18n("Firewall")

    property bool on: false
    property string zone: ""
    property bool stealth: false
    property var allowed: []      // services and ports
    property var known: []        // every service firewalld knows
    property bool busy: false
    function reload() {
        host.runAsync("systemctl", ["is-active", "firewalld"], (code, out) => {
            on = out.trim() === "active";
            if (!on) return;
            host.runAsync("firewall-cmd", ["--get-default-zone"], (c, z) => {
                zone = z.trim();
                host.runAsync("firewall-cmd", ["--permanent", "--zone=" + zone, "--get-target"], (c2, t) => stealth = t.trim() === "DROP");
                host.runAsync("firewall-cmd", ["--zone=" + zone, "--list-services"], (c3, sv) =>
                    host.runAsync("firewall-cmd", ["--zone=" + zone, "--list-ports"], (c4, ports) =>
                        allowed = sv.split(/\s+/).filter(x => x).map(x => ({ id: x, port: false }))
                            .concat(ports.split(/\s+/).filter(x => x).map(x => ({ id: x, port: true })))));
            });
        });
        if (!known.length)
            host.runAsync("firewall-cmd", ["--get-services"], (c, out) => known = out.split(/\s+/).filter(x => x).sort());
    }
    Component.onCompleted: reload()

    // Run firewalld changes as administrator, then reload its rules.
    function admin(script, args) {
        busy = true;
        host.runAsync("pkexec", ["sh", "-c", script, "sh"].concat(args), (code, out, err) => {
            busy = false;
            if (code !== 0 && code !== 126 && code !== 127) { errorDialog.subtitle = err || out; errorDialog.open(); }
            reload();
        }, 120000);
    }
    readonly property bool blockAll: zone === "block" || zone === "drop"
    function setBlockAll(block) {
        if (block) {
            host.writeConfig("mangoosrc", "Firewall", "PreviousZone", zone);
            admin('firewall-cmd --set-default-zone="$1"', [stealth ? "drop" : "block"]);
        } else {
            const back = host.readConfig("mangoosrc", "Firewall", "PreviousZone", "FedoraWorkstation") || "FedoraWorkstation";
            admin('firewall-cmd --set-default-zone="$1"', [back === "block" || back === "drop" ? "FedoraWorkstation" : back]);
        }
    }

    SettingsGroup {
        SettingsRow {
            label: i18n("Firewall")
            description: i18n("The firewall blocks unwanted incoming network connections. Apps and services you allow below can still receive them.")
            avatarIcon: "security-high-symbolic"
            avatarTint: "#ff9500"
            separator: false
            MacSwitch {
                checked: page.on
                enabled: !page.busy
                onToggled: page.admin(checked ? "systemctl enable --now firewalld" : "systemctl disable --now firewalld", [])
            }
        }
    }

    SettingsGroup {
        visible: page.on
        title: i18n("Options")
        SettingsRow {
            label: i18n("Block all incoming connections")
            description: i18n("Only connections your computer starts, and replies to them, get through. Sharing services stop working.")
            MacSwitch {
                enabled: !page.busy
                checked: page.blockAll
                onToggled: page.setBlockAll(checked)
            }
        }
        SettingsRow {
            label: i18n("Enable stealth mode")
            description: i18n("Your computer doesn't answer probes from the network, such as ping, instead of refusing them.")
            separator: false
            MacSwitch {
                enabled: !page.busy
                checked: page.stealth || page.zone === "drop"
                onToggled: page.admin('firewall-cmd --permanent --zone="$1" --set-target="$2" && firewall-cmd --reload', [page.zone, checked ? "DROP" : "default"])
            }
        }
    }

    SettingsGroup {
        visible: page.on && !page.blockAll
        title: i18n("Allowed Incoming Connections")
        Repeater {
            model: page.allowed
            delegate: SettingsRow {
                required property var modelData
                required property int index
                label: modelData.port ? i18n("Port %1", modelData.id) : modelData.id
                description: modelData.port ? "" : i18n("Service")
                separator: true
                QQC2.ToolButton {
                    icon.name: "list-remove-symbolic"
                    enabled: !page.busy
                    onClicked: page.admin('firewall-cmd --permanent --zone="$1" "$2" && firewall-cmd --reload',
                                          [page.zone, (modelData.port ? "--remove-port=" : "--remove-service=") + modelData.id])
                }
            }
        }
        SettingsRow {
            label: i18n("Allow a service")
            separator: false
            RowLayout {
                MacComboBox {
                    id: addBox
                    implicitWidth: 200
                    model: page.known.filter(k => !page.allowed.some(a => a.id === k))
                }
                QQC2.Button {
                    icon.name: "list-add-symbolic"
                    enabled: !page.busy && addBox.currentText !== ""
                    onClicked: page.admin('firewall-cmd --permanent --zone="$1" --add-service="$2" && firewall-cmd --reload', [page.zone, addBox.currentText])
                }
            }
        }
    }

    Kirigami.PromptDialog {
        id: errorDialog
        title: i18n("Couldn't Change the Firewall")
        standardButtons: Kirigami.Dialog.Ok
    }
}
