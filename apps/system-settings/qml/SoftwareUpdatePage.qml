// SPDX-License-Identifier: GPL-3.0-or-later
// General > Software Update, as on macOS 26: the update card (MangoOS's icon,
// the new version, Update Now, what it brings), then Installed and
// Automatic Updates. While it updates, the card is macOS's progress card:
// what is happening, the bar and the time left. One update covers the
// system image and Flatpak apps (Universal Blue's uupd, which the image
// runs); its JSON log says how far along it is. Checking needs no password;
// installing asks for one, as on macOS.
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
    property string newVersion: ""
    property string imageRef: ""
    property bool imageUpdate: false
    property var appUpdates: []
    property bool staged: false
    property string message: ""
    property bool automatic: host.runText("systemctl", ["is-enabled", "uupd.timer"]).trim() === "enabled"
    property string lastChecked: ""

    // ---- Progress while updating ----
    property real progress: 0
    property string stage: ""
    property int follower: 0
    property bool cancelling: false

    function check() {
        state = "checking";
        message = "";
        host.runAsync("rpm-ostree", ["status", "--json"], (code, out) => {
            let booted = null, stagedDigest = "";
            try {
                const deployments = JSON.parse(out).deployments || [];
                booted = deployments.find(d => d.booted);
                const staged = deployments.find(d => d.staged);
                // A start-up entry waiting with the same version (new start-up
                // options, say) isn't an update.
                page.staged = !!staged && !!booted
                    && staged["container-image-reference-digest"] !== booted["container-image-reference-digest"];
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
            host.runAsync("skopeo", ["inspect", "--format", "{{.Digest}} {{index .Labels \"org.opencontainers.image.version\"}}",
                                     "docker://" + page.imageRef], (c2, out2) => {
                if (c2 !== 0) {
                    page.state = "error";
                    page.message = i18n("Couldn't reach the update server. Check your internet connection.");
                    return;
                }
                const [digest, label] = out2.trim().split(/\s+/);
                page.newVersion = label && !label.startsWith("<") ? label : "";
                // New if neither the running system nor the one waiting for a
                // restart is the newest image.
                page.imageUpdate = digest !== installed && digest !== stagedDigest;
                host.runAsync("flatpak", ["remote-ls", "--updates", "--columns=application"], (c3, apps) => {
                    page.appUpdates = c3 === 0 ? apps.split("\n").filter(a => a.trim() !== "") : [];
                    page.lastChecked = Qt.formatTime(new Date(), Qt.locale().timeFormat(Locale.ShortFormat));
                    page.state = page.imageUpdate || page.appUpdates.length ? "available"
                        : page.staged ? "restart" : "current";
                }, 60000);
            }, 60000);
        }, 30000);
    }

    // uupd's steps (its "progress" of "total"): the system image takes most
    // of the time, the rest share what's left.
    readonly property real systemShare: 0.8
    function followLine(line) {
        let d;
        try { d = JSON.parse(line); } catch (e) { return; }
        const total = Math.max(2, d.total || 4);
        const out = String(d.output || "");
        if (d.module === "system") {
            // Installed from the USB stick, MangoOS updates through bootc:
            // uupd reports how far along the system image is (0-100) and
            // the stage, and passes on bootc's own progress (its bytes and
            // steps). Rebased from Bazzite, it updates through rpm-ostree,
            // whose "[3/10] Fetching" lines are read instead.
            let bootc = null;
            if (out.startsWith("{")) { try { bootc = JSON.parse(out); } catch (e) {} }
            if (bootc && bootc.type) {
                // As uupd weighs them: downloading 0-80, importing 80-90,
                // deploying 90-100.
                const stages = { pulling: [0, 80], importing: [80, 10], staging: [90, 10] };
                const st = stages[bootc.task];
                let part = -1;
                if (st && bootc.type === "ProgressBytes" && bootc.bytesTotal > 0)
                    part = st[0] + st[1] * Math.min(1, bootc.bytes / bootc.bytesTotal);
                else if (st && bootc.type === "ProgressSteps" && bootc.stepsTotal > 0)
                    part = st[0] + st[1] * Math.min(1, bootc.steps / bootc.stepsTotal);
                if (part >= 0) {
                    page.stage = bootc.task === "pulling" ? i18n("Downloading MangoOS %1…", page.newVersion)
                                                          : i18n("Preparing MangoOS %1…", page.newVersion);
                    page.progress = Math.max(page.progress, page.systemShare * part / 100);
                }
            } else if (d.status === "running" && typeof d.step_progress === "number" && d.description) {
                page.stage = d.description === "Downloading" ? i18n("Downloading MangoOS %1…", page.newVersion)
                                                             : i18n("Preparing MangoOS %1…", page.newVersion);
                page.progress = Math.max(page.progress, page.systemShare * Math.min(100, d.step_progress) / 100);
            }
            const fetched = /^\[(\d+)\/(\d+)\] Fetching/.exec(out);
            if (fetched) {
                page.stage = i18n("Downloading MangoOS %1…", page.newVersion);
                page.progress = Math.max(page.progress, page.systemShare * 0.85 * fetched[1] / fetched[2]);
            } else if (/Checking out|Staging|Writing|Pruned|Changes queued/.test(out)) {
                page.stage = i18n("Preparing MangoOS %1…", page.newVersion);
                page.progress = Math.max(page.progress, page.systemShare * 0.92);
            }
            if (d.status === "finished") page.progress = Math.max(page.progress, page.systemShare);
        } else if (d.module) {
            const step = Math.max(1, d.progress || 1);
            const share = (1 - page.systemShare) / (total - 1);
            page.stage = d.module === "flatpak" ? i18n("Updating apps…")
                       : d.module === "brew" ? i18n("Updating command-line tools…")
                       : i18n("Finishing up…");
            page.progress = Math.max(page.progress, page.systemShare + share * (step - 1 + (d.status === "finished" ? 1 : 0.3)));
        }
    }

    function updateNow() {
        state = "updating";
        progress = 0;
        stage = imageUpdate ? i18n("Preparing MangoOS %1…", newVersion) : i18n("Updating apps…");
        cancelling = false;
        // Follow uupd's log for how far along it is.
        follower = host.runLines("journalctl", ["-f", "-o", "cat", "-n", "0", "-u", "uupd-manual.service"],
                                 line => page.followLine(line), () => {});
        // Asks for the administrator password, then updates the system image,
        // Flatpaks and the rest in one go; returns when it is finished.
        host.runAsync("systemctl", ["start", "uupd-manual.service"], code => {
            host.stopRun(page.follower);
            page.follower = 0;
            if (page.cancelling) {
                page.check();
                return;
            }
            if (code !== 0) {
                page.state = "error";
                page.message = i18n("The update didn't finish. Try again, or check your internet connection.");
                return;
            }
            page.progress = 1;
            page.check();
        }, 0);
    }

    function cancelUpdate() {
        cancelling = true;
        host.runAsync("systemctl", ["stop", "uupd-manual.service"], () => {});
    }

    function restart() {
        // Plasma's own restart prompt (lets apps save first).
        host.launch("qdbus-qt6", ["org.kde.LogoutPrompt", "/LogoutPrompt", "promptReboot"]);
    }

    function readAutomatic() {
        host.runAsync("systemctl", ["is-enabled", "uupd.timer"], (code, out) => page.automatic = out.trim() === "enabled");
    }

    Component.onCompleted: check()
    Component.onDestruction: if (follower) host.stopRun(follower)

    // ---- The update card ------------------------------------------------------------------
    SettingsGroup {
        // While updating: macOS's progress card.
        ProgressCard {
            visible: page.state === "updating"
            title: page.stage
            value: page.progress
            cancellable: !page.cancelling
            detail: page.cancelling ? i18n("Stopping…") : ""
            onCancelRequested: page.cancelUpdate()
        }

        // Otherwise: what there is, and what to do about it.
        Item {
            visible: page.state !== "updating"
            Layout.fillWidth: true
            implicitHeight: head.implicitHeight + 24
            RowLayout {
                id: head
                anchors.left: parent.left; anchors.right: parent.right
                anchors.leftMargin: 10; anchors.rightMargin: 12
                anchors.verticalCenter: parent.verticalCenter
                spacing: 10
                Image {
                    Layout.alignment: Qt.AlignVCenter
                    source: Qt.resolvedUrl("../images/mangoos-logo.svg")
                    sourceSize: Qt.size(56, 56)
                    Layout.preferredWidth: 28
                    Layout.preferredHeight: 28
                }
                ColumnLayout {
                    Layout.fillWidth: true
                    spacing: 1
                    QQC2.Label {
                        Layout.fillWidth: true
                        wrapMode: Text.Wrap
                        text: page.state === "checking" ? i18n("Checking for updates…")
                            : page.state === "current" ? i18n("MangoOS is up to date")
                            : page.state === "available" ? (page.imageUpdate ? i18n("MangoOS %1", page.newVersion) : i18n("App updates"))
                            : page.state === "restart" ? i18n("Restart to finish installing")
                            : i18n("Couldn't check for updates")
                    }
                    QQC2.Label {
                        Layout.fillWidth: true
                        visible: text !== ""
                        wrapMode: Text.Wrap
                        opacity: 0.6
                        font.pointSize: Kirigami.Theme.smallFont.pointSize
                        text: page.state === "available"
                                ? [page.imageUpdate ? page.newVersion : "",
                                   page.appUpdates.length ? i18np("%1 app update", "%1 app updates", page.appUpdates.length) : ""].filter(t => t).join(" — ")
                            : page.state === "restart" ? i18n("The update is installed and starts the next time you restart.")
                            : page.state === "error" ? page.message
                            : page.state === "current" && page.lastChecked ? i18n("Checked at %1", page.lastChecked)
                            : ""
                    }
                }
                QQC2.BusyIndicator {
                    visible: page.state === "checking"
                    running: visible
                    implicitWidth: 18; implicitHeight: 18
                }
                QQC2.Button {
                    Layout.alignment: Qt.AlignVCenter
                    visible: ["available", "restart", "error", "current"].includes(page.state)
                    text: page.state === "available" ? i18n("Update Now")
                        : page.state === "restart" ? i18n("Restart Now")
                        : i18n("Check Again")
                    onClicked: page.state === "available" ? page.updateNow()
                        : page.state === "restart" ? page.restart()
                        : page.check()
                }
            }
        }

        // What the update brings, under a line, as macOS lists it.
        ColumnLayout {
            visible: page.state === "available"
            Layout.fillWidth: true
            Layout.leftMargin: 10
            Layout.rightMargin: 10
            Layout.bottomMargin: 12
            spacing: 10
            Kirigami.Separator { Layout.fillWidth: true; opacity: 0.6 }
            QQC2.Label {
                Layout.fillWidth: true
                wrapMode: Text.Wrap
                opacity: 0.6
                text: [page.imageUpdate ? i18n("This update brings the latest MangoOS improvements, bug fixes and security updates for your computer.") : "",
                       page.appUpdates.length ? i18n("Apps: %1", page.appUpdates.map(a => a.split(".").pop()).join(", ")) : ""].filter(t => t).join("\n\n")
            }
            Kirigami.Separator { Layout.fillWidth: true; opacity: 0.6 }
            QQC2.Label {
                Layout.fillWidth: true
                wrapMode: Text.Wrap
                opacity: 0.6
                text: i18n("The update installs in the background while you work; restart to start using it.")
            }
        }
    }

    // ---- Installed -------------------------------------------------------------------------
    SettingsGroup {
        SettingsRow {
            label: i18n("Installed")
            separator: false
            QQC2.Label {
                text: page.version ? i18n("MangoOS %1", page.version) : ""
                opacity: 0.6
            }
        }
    }

    // ---- Automatic updates ------------------------------------------------------------------
    SettingsGroup {
        footer: i18n("MangoOS checks for updates in the background and installs them; they take effect the next time you restart.")
        SettingsRow {
            label: i18n("Automatic Updates")
            separator: false
            MacSwitch {
                id: autoSwitch
                checked: page.automatic
                // Asks for the administrator password.
                // Back to the real state once done: a cancelled password or a
                // failed change must not leave the switch showing it.
                onToggled: host.runAsync("systemctl", [checked ? "enable" : "disable", "--now", "uupd.timer"], () => {
                    autoSwitch.checked = Qt.binding(() => page.automatic);
                    page.readAutomatic();
                })
            }
        }
    }
}
