// SPDX-License-Identifier: GPL-3.0-or-later
// General > Software Update, as on macOS: is MangoOS up to date, Update Now,
// Restart to finish, and automatic updates. One update covers the system
// image and Flatpak apps (Universal Blue's uupd, which the image runs).
// Checking needs no password; installing asks for one, as on macOS.
import QtQuick
import QtQuick.Controls as QQC2
import QtQuick.Layouts
import org.kde.kirigami as Kirigami

SettingsPage {
    id: page
    title: i18n("Software Update")

    // checking, current, available, updating, restart, error
    property string state: "checking"
    property string version: ""
    property string imageRef: ""
    property bool imageUpdate: false
    property var appUpdates: []
    property bool staged: false
    property string message: ""
    property bool automatic: false
    property string lastChecked: ""

    function check() {
        state = "checking";
        message = "";
        host.runAsync("rpm-ostree", ["status", "--json"], (code, out) => {
            let booted = null, stagedDigest = "";
            try {
                const deployments = JSON.parse(out).deployments || [];
                booted = deployments.find(d => d.booted);
                const staged = deployments.find(d => d.staged);
                page.staged = !!staged;
                stagedDigest = staged ? staged["container-image-reference-digest"] || "" : "";
            } catch (e) {}
            if (!booted) {
                page.state = "error";
                page.message = i18n("Couldn't read the installed system.");
                return;
            }
            page.version = booted.version || "";
            // "ostree-unverified-registry:ghcr.io/x/y:latest" -> "ghcr.io/x/y:latest"
            page.imageRef = String(booted["container-image-reference"] || "").replace(/^ostree-[a-z-]+:(registry:|docker:\/\/)?/, "");
            const installed = booted["container-image-reference-digest"] || "";
            host.runAsync("skopeo", ["inspect", "--format", "{{.Digest}}", "docker://" + page.imageRef], (c2, digest) => {
                if (c2 !== 0) {
                    page.state = "error";
                    page.message = i18n("Couldn't reach the update server. Check your internet connection.");
                    return;
                }
                // New if neither the running system nor the one waiting for a
                // restart is the newest image.
                page.imageUpdate = digest.trim() !== installed && digest.trim() !== stagedDigest;
                host.runAsync("flatpak", ["remote-ls", "--updates", "--columns=application"], (c3, apps) => {
                    page.appUpdates = c3 === 0 ? apps.split("\n").filter(a => a.trim() !== "") : [];
                    page.lastChecked = Qt.formatTime(new Date(), Qt.locale().timeFormat(Locale.ShortFormat));
                    page.state = page.imageUpdate || page.appUpdates.length ? "available"
                        : page.staged ? "restart" : "current";
                }, 60000);
            }, 60000);
        }, 30000);
    }

    function updateNow() {
        state = "updating";
        // Asks for the administrator password, then updates the system image,
        // Flatpaks and the rest in one go; returns when it is finished.
        host.runAsync("systemctl", ["start", "uupd-manual.service"], code => {
            if (code !== 0) {
                page.state = "error";
                page.message = i18n("The update didn't finish. Try again, or check your internet connection.");
                return;
            }
            page.check();
        }, 0);
    }

    function restart() {
        // Plasma's own restart prompt (lets apps save first).
        host.launch("qdbus-qt6", ["org.kde.LogoutPrompt", "/LogoutPrompt", "promptReboot"]);
    }

    function readAutomatic() {
        host.runAsync("systemctl", ["is-enabled", "uupd.timer"], (code, out) => page.automatic = out.trim() === "enabled");
    }

    Component.onCompleted: { check(); readAutomatic(); }

    // ---- Automatic updates ------------------------------------------------------------------
    SettingsGroup {
        footer: i18n("MangoOS checks for updates in the background and installs them; they take effect the next time you restart.")
        SettingsRow {
            label: i18n("Automatic updates")
            description: page.automatic ? i18n("MangoOS and apps") : i18n("Off")
            separator: false
            MacSwitch {
                checked: page.automatic
                // Asks for the administrator password.
                onToggled: host.runAsync("systemctl", [checked ? "enable" : "disable", "--now", "uupd.timer"], () => page.readAutomatic())
            }
        }
    }

    // ---- Status card ----------------------------------------------------------------------
    SettingsGroup {
        Item {
            Layout.fillWidth: true
            implicitHeight: card.implicitHeight + 28
            RowLayout {
                id: card
                anchors.left: parent.left; anchors.right: parent.right
                anchors.margins: 14
                anchors.verticalCenter: parent.verticalCenter
                spacing: 14
                Rectangle {
                    Layout.alignment: Qt.AlignTop
                    implicitWidth: 48; implicitHeight: 48
                    radius: 12
                    gradient: Gradient {
                        GradientStop { position: 0; color: "#5ac8fa" }
                        GradientStop { position: 1; color: "#007aff" }
                    }
                    Kirigami.Icon { anchors.centerIn: parent; width: 30; height: 30; source: "system-software-update-symbolic"; isMask: true; color: "white" }
                }
                ColumnLayout {
                    Layout.fillWidth: true
                    spacing: 2
                    QQC2.Label {
                        Layout.fillWidth: true
                        font.weight: Font.DemiBold
                        wrapMode: Text.Wrap
                        text: page.state === "checking" ? i18n("Checking for updates…")
                            : page.state === "current" ? i18n("MangoOS is up to date")
                            : page.state === "available" ? i18n("Updates are available")
                            : page.state === "updating" ? i18n("Updating…")
                            : page.state === "restart" ? i18n("Restart to finish installing")
                            : i18n("Couldn't check for updates")
                    }
                    QQC2.Label {
                        Layout.fillWidth: true
                        wrapMode: Text.Wrap
                        opacity: 0.6
                        text: page.state === "available"
                                ? [page.imageUpdate ? i18n("A new version of MangoOS") : "",
                                   page.appUpdates.length ? i18np("%1 app update", "%1 app updates", page.appUpdates.length) : ""].filter(t => t).join(" · ")
                            : page.state === "updating" ? i18n("This can take a while. You can keep using your computer.")
                            : page.state === "restart" ? i18n("The update is installed and starts the next time you restart.")
                            : page.state === "error" ? page.message
                            : page.version ? i18n("MangoOS %1", page.version) + (page.lastChecked ? " · " + i18n("Checked at %1", page.lastChecked) : "") : ""
                    }
                    QQC2.ProgressBar {
                        visible: page.state === "updating" || page.state === "checking"
                        indeterminate: true
                        Layout.fillWidth: true
                        Layout.topMargin: 4
                    }
                }
                QQC2.Button {
                    Layout.alignment: Qt.AlignTop
                    visible: ["available", "restart", "error", "current"].includes(page.state)
                    highlighted: page.state === "available" || page.state === "restart"
                    text: page.state === "available" ? i18n("Update Now")
                        : page.state === "restart" ? i18n("Restart Now")
                        : i18n("Check Again")
                    onClicked: page.state === "available" ? page.updateNow()
                        : page.state === "restart" ? page.restart()
                        : page.check()
                }
            }
        }
    }

    // ---- Apps waiting for an update ------------------------------------------------------
    SettingsGroup {
        title: i18n("App Updates")
        visible: page.state === "available" && page.appUpdates.length > 0
        Repeater {
            model: page.appUpdates
            delegate: SettingsRow {
                required property string modelData
                required property int index
                label: modelData.split(".").pop()
                description: modelData
                separator: index < page.appUpdates.length - 1
            }
        }
    }
}
