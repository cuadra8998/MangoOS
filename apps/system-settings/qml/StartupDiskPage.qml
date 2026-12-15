// SPDX-License-Identifier: GPL-3.0-or-later
// General > Startup Disk. On macOS you pick the volume to start from; on
// MangoOS every update keeps the previous version of the system, and this
// is where you choose to start from it instead (rpm-ostree rollback).
import QtQuick
import QtQuick.Controls as QQC2
import QtQuick.Layouts
import org.kde.kirigami as Kirigami

SettingsPage {
    id: page
    title: i18n("Startup Disk")

    property var versions: []   // { label, date, booted, staged, rollback }
    property bool changed: false

    function when(seconds) {
        return seconds ? Qt.formatDateTime(new Date(seconds * 1000), Qt.locale().dateTimeFormat(Locale.ShortFormat)) : "";
    }
    function read() {
        host.runAsync("rpm-ostree", ["status", "--json"], (code, out) => {
            try {
                const list = JSON.parse(out).deployments || [];
                const bootedIndex = list.findIndex(d => d.booted);
                page.versions = list.map((d, i) => ({
                    // MangoOS's version; older builds only carry the base
                    // version, so the image id tells them apart.
                    label: "MangoOS " + (d.version || "") + "  (" + String(d["container-image-reference-digest"] || "").replace("sha256:", "").slice(0, 7) + ")",
                    date: page.when(d.timestamp),
                    booted: !!d.booted,
                    staged: !!d.staged,
                    // The first one after the running one is what a rollback starts.
                    rollback: !d.booted && !d.staged && i > bootedIndex,
                }));
            } catch (e) {
                page.versions = [];
            }
        });
    }
    // Verbose mode: start without the boot screen, showing Linux's startup
    // messages (the rhgb and quiet kernel options removed).
    property bool verbose: false
    property bool verbosePending: false
    property bool verboseBusy: false
    function readVerbose() {
        host.runAsync("rpm-ostree", ["kargs"], (code, out) => {
            const args = out.trim().split(/\s+/);
            page.verbose = !(args.includes("rhgb") && args.includes("quiet"));
        });
    }
    function setVerbose(on) {
        page.verboseBusy = true;
        // Asks for the administrator password; takes effect at the next restart.
        const args = on ? ["kargs", "--delete-if-present=rhgb", "--delete-if-present=quiet"]
                        : ["kargs", "--append-if-missing=rhgb", "--append-if-missing=quiet"];
        host.runAsync("rpm-ostree", args, code => {
            page.verboseBusy = false;
            if (code === 0) page.verbosePending = true;
            page.readVerbose();
            page.read();
        }, 0);
    }
    Component.onCompleted: { read(); readVerbose(); }

    SettingsGroup {
        footer: i18n("Each update keeps the version before it. If something stops working after an update, you can start from the previous version.")
        Repeater {
            model: page.versions
            delegate: SettingsRow {
                required property var modelData
                required property int index
                label: modelData.label
                description: [modelData.date,
                              modelData.booted ? i18n("Running now") : modelData.staged ? i18n("Starts at the next restart") : i18n("Previous version")].filter(t => t).join(" · ")
                separator: index < page.versions.length - 1
                Kirigami.Icon {
                    visible: modelData.booted
                    implicitWidth: 16; implicitHeight: 16
                    source: "checkmark-symbolic"
                    color: Kirigami.Theme.highlightColor
                }
            }
        }
    }

    RowLayout {
        Layout.alignment: Qt.AlignRight
        Layout.topMargin: 6
        spacing: 8
        QQC2.Label {
            visible: page.changed
            text: i18n("Restart to start from the previous version.")
            opacity: 0.6
        }
        QQC2.Button {
            text: page.changed ? i18n("Restart…") : i18n("Use Previous Version…")
            enabled: page.changed || page.versions.some(v => v.rollback)
            onClicked: {
                if (page.changed) {
                    host.launch("qdbus-qt6", ["org.kde.LogoutPrompt", "/LogoutPrompt", "promptReboot"]);
                    return;
                }
                // Asks for the administrator password.
                host.runAsync("rpm-ostree", ["rollback"], code => {
                    if (code === 0) page.changed = true;
                    page.read();
                }, 0);
            }
        }
    }

    SettingsGroup {
        Layout.topMargin: 14
        title: i18n("Startup")
        footer: page.verbosePending ? i18n("Takes effect the next time you restart.") : ""
        SettingsRow {
            label: i18n("Show startup details (verbose mode)")
            description: i18n("Show Linux's startup messages instead of the MangoOS boot screen. Useful when something goes wrong while starting up.")
            separator: false
            MacSwitch {
                enabled: !page.verboseBusy
                checked: page.verbose
                onToggled: { const want = checked; checked = Qt.binding(() => page.verbose); page.setVerbose(want); }
            }
        }
    }
}
