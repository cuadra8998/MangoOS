// SPDX-License-Identifier: GPL-3.0-or-later
// General > Sharing, as on macOS Tahoe: what this computer shares, and its
// name on the network. Screen Sharing is KDE's remote desktop (RDP);
// Remote Login is SSH. Switching services asks for the administrator
// password, as on macOS.
import QtQuick
import QtQuick.Controls as QQC2
import QtQuick.Layouts
import org.kde.kirigami as Kirigami

SettingsPage {
    id: page
    title: i18n("Sharing")

    property bool remoteLogin: false
    property bool screenSharing: false
    property string hostname: ""

    function read() {
        host.runAsync("systemctl", ["is-enabled", "sshd.service"], (c, out) => page.remoteLogin = out.trim() === "enabled");
        host.runAsync("systemctl", ["--user", "is-active", "app-org.kde.krdpserver.service"], (c, out) => page.screenSharing = out.trim() === "active");
        host.runAsync("hostnamectl", ["hostname"], (c, out) => page.hostname = out.trim());
    }
    Component.onCompleted: read()

    SettingsGroup {
        title: i18n("Content & Media")
        SettingsRow {
            label: i18n("Screen Sharing")
            description: page.screenSharing ? i18n("On – others can see and control this screen with a password") : i18n("Off")
            separator: false
            RowLayout {
                spacing: 8
                QQC2.Button {
                    icon.name: "help-about-symbolic"
                    display: QQC2.AbstractButton.IconOnly
                    flat: true
                    QQC2.ToolTip.text: i18n("Screen Sharing options")
                    QQC2.ToolTip.visible: hovered
                    onClicked: applicationWindow().openSubpage("kcm_krdpserver", i18n("Screen Sharing"))
                }
                MacSwitch {
                    checked: page.screenSharing
                    onToggled: host.runAsync("systemctl", ["--user", checked ? "start" : "stop", "app-org.kde.krdpserver.service"], () => page.read())
                }
            }
        }
    }

    SettingsGroup {
        title: i18n("Advanced")
        SettingsRow {
            label: i18n("Remote Login")
            description: i18n("Lets people sign in to this computer with SSH")
            separator: false
            MacSwitch {
                checked: page.remoteLogin
                onToggled: host.runAsync("systemctl", [checked ? "enable" : "disable", "--now", "sshd.service"], () => page.read())
            }
        }
    }

    SettingsGroup {
        SettingsRow {
            label: i18n("Local hostname")
            description: page.hostname ? page.hostname + ".local" : ""
            separator: false
            QQC2.Button { text: i18n("Edit…"); onClicked: { nameField.text = page.hostname; nameDialog.open(); } }
        }
    }

    Kirigami.Dialog {
        id: nameDialog
        title: i18n("Local Hostname")
        standardButtons: Kirigami.Dialog.Cancel | Kirigami.Dialog.Ok
        padding: Kirigami.Units.largeSpacing
        // Letters, digits and hyphens, as a network name allows.
        onAccepted: {
            const name = nameField.text.trim().replace(/[^A-Za-z0-9-]+/g, "-").replace(/^-+|-+$/g, "");
            if (name) host.runAsync("hostnamectl", ["set-hostname", name], () => page.read());
        }
        ColumnLayout {
            QQC2.Label { text: i18n("Computers on your local network can reach this computer at this address:") ; wrapMode: Text.Wrap; Layout.maximumWidth: 320 }
            RowLayout {
                QQC2.TextField { id: nameField; Layout.fillWidth: true }
                QQC2.Label { text: ".local"; opacity: 0.6 }
            }
        }
    }
}
