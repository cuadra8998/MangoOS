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
    // The switch waits for the real state: rpm-ostree can take a while (or
    // be busy with an update), and an "off" shown meanwhile read as the state.
    property bool verboseKnown: false
    function applyArgs(text) {
        const args = String(text || "").trim().split(/\s+/);
        page.verbose = !(args.includes("rhgb") && args.includes("quiet"));
        page.verboseKnown = true;
    }
    function readVerbose() {
        // What the next start uses; if rpm-ostree can't say, what this one used.
        host.runAsync("rpm-ostree", ["kargs"], (code, out) => {
            if (code === 0 && String(out).trim() !== "") {
                page.applyArgs(out);
                return;
            }
            host.runAsync("cat", ["/proc/cmdline"], (code2, out2) => {
                if (code2 === 0) page.applyArgs(out2);
            });
        });
    }
    onVisibleChanged: if (visible && !verboseBusy) readVerbose()
    // rpm-ostree writes a whole new start-up entry, which takes a minute or
    // two and says nothing about how far along it is; the bar moves with the
    // steps it prints and, between them, with the time it usually takes.
    property real verboseProgress: 0
    property string verboseStage: ""
    property double verboseStarted: 0
    Timer {
        interval: 500; repeat: true
        running: page.verboseBusy
        // Eases towards 90% over about 90 seconds; the end fills the rest.
        onTriggered: {
            const t = (Date.now() - page.verboseStarted) / 1000;
            page.verboseProgress = Math.max(page.verboseProgress, 0.9 * (1 - Math.exp(-t / 45)));
        }
    }
    function verboseLine(line) {
        if (/Checking out|Copying/.test(line)) {
            page.verboseStage = i18n("Preparing the start-up entry…");
            page.verboseProgress = Math.max(page.verboseProgress, 0.35);
        } else if (/Writing|Staging|Bootloader|Pruned|Freed/.test(line)) {
            page.verboseStage = i18n("Saving the start-up entry…");
            page.verboseProgress = Math.max(page.verboseProgress, 0.85);
        }
    }
    function setVerbose(on) {
        page.verboseBusy = true;
        page.verboseProgress = 0;
        page.verboseStarted = Date.now();
        page.verboseStage = on ? i18n("Turning on verbose mode…") : i18n("Turning off verbose mode…");
        // Asks for the administrator password; takes effect at the next restart.
        const args = on ? ["kargs", "--delete-if-present=rhgb", "--delete-if-present=quiet"]
                        : ["kargs", "--append-if-missing=rhgb", "--append-if-missing=quiet"];
        host.runLines("rpm-ostree", args, line => page.verboseLine(line), code => {
            page.verboseProgress = 1;
            page.verboseBusy = false;
            if (code === 0) page.verbosePending = true;
            page.readVerbose();
            page.read();
        });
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
                enabled: page.verboseKnown && !page.verboseBusy
                checked: page.verbose
                onToggled: { const want = checked; checked = Qt.binding(() => page.verbose); page.setVerbose(want); }
            }
        }
        ProgressCard {
            visible: page.verboseBusy
            title: page.verboseStage
            value: page.verboseProgress
        }
    }
}
