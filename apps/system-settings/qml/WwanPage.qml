// SPDX-License-Identifier: GPL-3.0-or-later
// WWAN (a mobile broadband card), from Network, in the style of the other
// network pages: the card with its switch and status, what it's connected
// to, general settings (roaming, Low Data Mode, preferred network, the SIM's
// PIN) and the APN profiles to connect with (add, edit, use, delete).
// Backed by ModemManager (mmcli) for the card and SIM, NetworkManager
// (nmcli) for the switch and the profiles: each APN profile is a
// NetworkManager mobile broadband connection.
import QtQuick
import QtQuick.Controls as QQC2
import QtQuick.Layouts
import org.kde.kirigami as Kirigami

SettingsPage {
    id: page
    title: i18n("WWAN")

    property string modem: ""           // ModemManager's index of the card
    property var generic: ({})          // mmcli's "generic"
    property var gpp: ({})              // mmcli's "3gpp"
    property bool radioOn: true         // nmcli radio wwan
    property var profiles: []           // [{ name, uuid, active, auto, apn, user, homeOnly, ipv6, metered }]
    property string busy: ""

    function parseJson(text) { try { return JSON.parse(text); } catch (e) { return {}; } }
    function fields(line) { return line.replace(/\\:/g, "\u0001").split(":").map(x => x.replace(/\u0001/g, ":")); }
    function known(v) { return v && v !== "--" ? v : ""; }

    function reload() {
        host.runAsync("mmcli", ["-L", "-J"], (code, out) => {
            const list = parseJson(out)["modem-list"] || [];
            modem = list.length ? String(list[0]).split("/").pop() : "";
            if (!modem) { generic = {}; gpp = {}; return; }
            host.runAsync("mmcli", ["-m", modem, "-J"], (c2, o2) => {
                const m = parseJson(o2).modem || {};
                generic = m.generic || {};
                gpp = m["3gpp"] || {};
            });
        });
        host.runAsync("nmcli", ["radio", "wwan"], (code, out) => radioOn = out.trim() === "enabled");
        host.runAsync("nmcli", ["-t", "-f", "NAME,UUID,TYPE,ACTIVE,AUTOCONNECT", "connection", "show"], (code, out) => {
            const list = out.split("\n").filter(l => l).map(fields).filter(f => f[2] === "gsm");
            if (!list.length) { profiles = []; return; }
            let left = list.length;
            const read = [];
            list.forEach((f, i) => host.runAsync("nmcli", ["-t", "-f", "gsm.apn,gsm.username,gsm.home-only,ipv6.method,connection.metered", "connection", "show", f[1]], (c2, o2) => {
                const map = {};
                o2.split("\n").forEach(l => { const k = l.indexOf(":"); if (k > 0) map[l.slice(0, k)] = l.slice(k + 1).replace(/\\:/g, ":"); });
                read[i] = { name: f[0], uuid: f[1], active: f[3] === "yes", auto: f[4] === "yes", apn: known(map["gsm.apn"]),
                            user: known(map["gsm.username"]), homeOnly: map["gsm.home-only"] === "yes",
                            ipv6: map["ipv6.method"] !== "ignore" && map["ipv6.method"] !== "disabled", metered: map["connection.metered"] === "yes" };
                if (--left === 0) profiles = read;
            }));
        });
    }
    Component.onCompleted: reload()
    onVisibleChanged: if (visible) reload()
    Timer { interval: 5000; repeat: true; running: page.visible; onTriggered: page.reload() }

    // ---- What the card says ----------------------------------------------------------------------
    readonly property string modemState: generic.state || ""
    readonly property bool noSim: !!modem && (!known(generic.sim) || generic["state-failed-reason"] === "sim-missing")
    readonly property string lockNeeded: known(generic["unlock-required"]) === "none" ? "" : known(generic["unlock-required"])
    readonly property bool connected: modemState === "connected" || profiles.some(p => p.active)
    readonly property bool roaming: gpp["registration-state"] === "roaming"
    readonly property int signalQuality: Number((generic["signal-quality"] || {}).value || 0)
    readonly property string carrier: known(gpp["operator-name"])
    readonly property string technology: (generic["access-technologies"] || []).map(t => ({ "lte": "LTE", "5gnr": "5G", "umts": "3G", "hsdpa": "3G", "hsupa": "3G",
        "hspa": "3G", "hspa-plus": "3G", "edge": "EDGE", "gprs": "GPRS", "gsm": "GSM", "evdo0": "EV-DO", "evdoa": "EV-DO", "1xrtt": "1xRTT" }[t] || t.toUpperCase())).filter((t, i, a) => a.indexOf(t) === i).join(", ")
    function statusText() {
        if (!modem) return i18n("Not available");
        if (!radioOn) return i18n("Off");
        if (noSim) return i18n("No SIM card");
        if (lockNeeded) return i18n("SIM locked");
        if (connected) return roaming ? i18n("Connected (roaming)") : i18n("Connected");
        if (modemState === "searching") return i18n("Searching…");
        if (modemState === "connecting") return i18n("Connecting…");
        return i18n("Not connected");
    }
    function statusDot() {
        if (!modem || !radioOn) return "#8e8e93";
        if (connected) return "#34c759";
        if (noSim || lockNeeded) return "#ff3b30";
        return "#ffcc00";
    }

    // Preferred network: ModemManager's "allowed: 3g, 4g; preferred: 4g" combinations.
    readonly property var modeChoices: (generic["supported-modes"] || []).map(m => {
        const a = /allowed:\s*([^;]+)/.exec(m), p = /preferred:\s*(\S+)/.exec(m);
        const allowed = a ? a[1].trim() : "", preferred = p && p[1] !== "none" ? p[1] : "";
        const label = allowed.split(",").map(x => x.trim().toUpperCase()).reverse().join(", ") + (preferred ? " " + i18n("(prefer %1)", preferred.toUpperCase()) : "");
        return { label: label, allowed: allowed.replace(/\s+/g, "").replace(/,/g, "|"), preferred: preferred, raw: m.replace(/\s+/g, " ").trim() };
    })
    readonly property int currentMode: {
        const cur = (generic["current-modes"] || "").replace(/\s+/g, " ").trim();
        return modeChoices.findIndex(c => c.raw === cur);
    }

    function setAll(prop, value) {
        busy = prop;
        let left = profiles.length;
        if (!left) { busy = ""; return; }
        profiles.forEach(p => host.runAsync("nmcli", ["connection", "modify", p.uuid, prop, value], (code, out, err) => {
            if (code !== 0) errorDialog.show(err || out);
            if (--left === 0) { busy = ""; reload(); }
        }));
    }

    // ---- The card and its switch -----------------------------------------------------------------
    SettingsGroup {
        SettingsRow {
            label: i18n("WWAN")
            description: page.statusText()
            dot: page.statusDot()
            avatarIcon: "network-mobile-100-symbolic"
            separator: false
            MacSwitch {
                enabled: !!page.modem
                checked: page.radioOn
                onToggled: host.runAsync("nmcli", ["radio", "wwan", checked ? "on" : "off"], () => page.reload())
            }
        }
    }

    // ---- What it's connected to ------------------------------------------------------------------
    SettingsGroup {
        visible: !!page.modem && page.radioOn
        SettingsRow { label: i18n("Carrier"); QQC2.Label { text: page.carrier || i18n("Unknown"); opacity: 0.6 } }
        SettingsRow { label: i18n("Signal"); QQC2.Label { text: page.signalQuality ? page.signalQuality + "%" : "—"; opacity: 0.6 } }
        SettingsRow { label: i18n("Network"); QQC2.Label { text: page.technology || "—"; opacity: 0.6 } }
        SettingsRow { label: i18n("Roaming"); QQC2.Label { text: page.roaming ? i18n("Yes") : i18n("No"); opacity: 0.6 } }
        SettingsRow {
            visible: (page.generic["own-numbers"] || []).length > 0
            label: i18n("Phone number")
            QQC2.Label { text: (page.generic["own-numbers"] || []).join(", "); opacity: 0.6 }
        }
        SettingsRow {
            label: i18n("Card")
            QQC2.Label { text: [page.known(page.generic.manufacturer), page.known(page.generic.model)].filter(x => x).join(" "); opacity: 0.6; elide: Text.ElideRight; Layout.maximumWidth: 320 }
        }
        SettingsRow {
            label: i18n("IMEI")
            separator: false
            QQC2.Label { text: page.known(page.generic["equipment-identifier"]); opacity: 0.6 }
        }
    }

    // ---- General ---------------------------------------------------------------------------------
    SettingsGroup {
        visible: !!page.modem
        title: i18n("General")
        SettingsRow {
            label: i18n("Allow roaming")
            description: i18n("Connect on other carriers' networks when yours isn't available. Charges may apply.")
            MacSwitch {
                enabled: page.profiles.length > 0 && page.busy === ""
                checked: page.profiles.length > 0 && !page.profiles.every(p => p.homeOnly)
                onToggled: page.setAll("gsm.home-only", checked ? "no" : "yes")
            }
        }
        SettingsRow {
            label: i18n("Low Data Mode")
            description: i18n("Apps and updates use less data over WWAN (it's treated as metered).")
            MacSwitch {
                enabled: page.profiles.length > 0 && page.busy === ""
                checked: page.profiles.length > 0 && page.profiles.every(p => p.metered)
                onToggled: page.setAll("connection.metered", checked ? "yes" : "unknown")
            }
        }
        SettingsRow {
            visible: page.modeChoices.length > 1
            label: i18n("Preferred network")
            MacComboBox {
                implicitWidth: 200
                model: page.modeChoices.map(c => c.label)
                currentIndex: page.currentMode
                onActivated: index => {
                    const c = page.modeChoices[index];
                    const args = ["-m", page.modem, "--set-allowed-modes=" + c.allowed];
                    if (c.preferred) args.push("--set-preferred-mode=" + c.preferred);
                    host.runAsync("mmcli", args, (code, out, err) => { if (code !== 0) errorDialog.show(err || out); page.reload(); }, 30000);
                }
            }
        }
        SettingsRow {
            label: i18n("SIM card")
            separator: false
            RowLayout {
            spacing: 8
            QQC2.Label {
                text: page.noSim ? i18n("No SIM card") : page.lockNeeded === "sim-puk" || page.lockNeeded === "sim-puk2" ? i18n("Locked (PUK needed)")
                    : page.lockNeeded ? i18n("Locked (PIN needed)") : i18n("Ready")
                opacity: 0.6
            }
            QQC2.Button {
                visible: !!page.lockNeeded && !page.noSim
                text: i18n("Unlock…")
                onClicked: pinDialog.open()
            }
            }
        }
    }

    // ---- APN profiles ----------------------------------------------------------------------------
    SettingsGroup {
        visible: !!page.modem
        title: i18n("APN Profiles")
        footer: i18n("Your carrier tells you its APN (Access Point Name). The profile in use is checked.")
        QQC2.Label {
            visible: page.profiles.length === 0
            Layout.fillWidth: true
            Layout.margins: 12
            text: i18n("No APN profiles. Add one with your carrier's APN to connect.")
            opacity: 0.6
            wrapMode: Text.Wrap
        }
        Repeater {
            model: page.profiles
            delegate: SettingsRow {
                required property var modelData
                required property int index
                label: modelData.name
                description: modelData.apn ? i18n("APN: %1", modelData.apn) : i18n("No APN")
                separator: index < page.profiles.length - 1
                RowLayout {
                spacing: 8
                Kirigami.Icon { visible: modelData.active; implicitWidth: 16; implicitHeight: 16; source: "checkmark"; color: "#0a84ff"; isMask: true }
                QQC2.Button {
                    visible: !modelData.active
                    enabled: page.busy === "" && page.radioOn && !page.noSim && !page.lockNeeded
                    text: page.busy === modelData.uuid ? i18n("Connecting…") : i18n("Use")
                    onClicked: {
                        page.busy = modelData.uuid;
                        host.runAsync("nmcli", ["connection", "up", modelData.uuid], (code, out, err) => {
                            page.busy = "";
                            if (code !== 0) errorDialog.show(err || out);
                            page.reload();
                        }, 90000);
                    }
                }
                QQC2.Button { text: i18n("Edit…"); onClicked: profileDialog.edit(modelData) }
                }
            }
        }
    }

    RowLayout {
        visible: !!page.modem
        Layout.fillWidth: true
        Item { Layout.fillWidth: true }
        QQC2.Button { text: i18n("Add Profile…"); onClicked: profileDialog.edit(null) }
    }

    QQC2.Label {
        visible: !page.modem
        Layout.fillWidth: true
        text: i18n("No WWAN card is connected.")
        opacity: 0.6
        horizontalAlignment: Text.AlignHCenter
    }

    // ---- A profile: add or edit --------------------------------------------------------------------
    Kirigami.Dialog {
        id: profileDialog
        property var profile: null
        title: profile ? profile.name : i18n("New APN Profile")
        padding: 16
        preferredWidth: Kirigami.Units.gridUnit * 26
        standardButtons: Kirigami.Dialog.Cancel | Kirigami.Dialog.Save
        Component.onCompleted: standardButton(Kirigami.Dialog.Save).enabled = Qt.binding(() => nameField.text.trim().length > 0 && apnField.text.trim().length > 0)
        function edit(p) {
            profile = p;
            nameField.text = p ? p.name : (page.carrier || i18n("Mobile Broadband"));
            apnField.text = p ? p.apn : "";
            userField.text = p ? p.user : "";
            passField.text = "";
            passField.placeholderText = p ? i18n("Unchanged") : i18n("Optional");
            ipBox.currentIndex = p && !p.ipv6 ? 0 : 1;
            autoBox.checked = p ? p.auto : true;
            open();
        }
        onAccepted: {
            const settings = ["connection.id", nameField.text.trim(), "gsm.apn", apnField.text.trim(), "gsm.username", userField.text.trim(),
                              "ipv4.method", "auto", "ipv6.method", ipBox.currentIndex === 0 ? "ignore" : "auto",
                              "connection.autoconnect", autoBox.checked ? "yes" : "no"];
            if (passField.text) settings.push("gsm.password", passField.text);
            const done = (code, out, err) => { if (code !== 0) errorDialog.show(err || out); page.reload(); };
            if (profile) {
                host.runAsync("nmcli", ["connection", "modify", profile.uuid].concat(settings), done);
            } else {
                // A new profile follows the general settings the others have.
                const others = page.profiles;
                settings.push("gsm.home-only", others.length && others.every(p => p.homeOnly) ? "yes" : "no",
                              "connection.metered", others.length && others.every(p => p.metered) ? "yes" : "unknown");
                host.runAsync("nmcli", ["connection", "add", "type", "gsm", "ifname", "*"].concat(settings), done);
            }
        }
        customFooterActions: Kirigami.Action {
            visible: !!profileDialog.profile
            text: i18n("Delete Profile…")
            onTriggered: { deleteDialog.profile = profileDialog.profile; profileDialog.close(); deleteDialog.open(); }
        }
        Kirigami.FormLayout {
            QQC2.TextField { id: nameField; Kirigami.FormData.label: i18n("Name:") }
            QQC2.TextField { id: apnField; Kirigami.FormData.label: i18n("APN:"); placeholderText: i18n("e.g. internet") }
            QQC2.TextField { id: userField; Kirigami.FormData.label: i18n("Username:"); placeholderText: i18n("Optional") }
            QQC2.TextField { id: passField; Kirigami.FormData.label: i18n("Password:"); echoMode: TextInput.Password }
            MacComboBox { id: ipBox; Kirigami.FormData.label: i18n("IP type:"); implicitWidth: 160; model: [i18n("IPv4"), i18n("IPv4 and IPv6")] }
            QQC2.CheckBox { id: autoBox; Kirigami.FormData.label: ""; text: i18n("Connect automatically") }
        }
    }

    Kirigami.PromptDialog {
        id: deleteDialog
        property var profile: null
        title: profile ? i18n("Delete “%1”?", profile.name) : ""
        subtitle: i18n("Its APN and any saved password are removed.")
        standardButtons: Kirigami.Dialog.Cancel
        customFooterActions: Kirigami.Action {
            text: i18n("Delete")
            onTriggered: host.runAsync("nmcli", ["connection", "delete", deleteDialog.profile.uuid], () => { deleteDialog.close(); page.reload(); })
        }
    }

    // ---- The SIM's PIN ---------------------------------------------------------------------------
    Kirigami.Dialog {
        id: pinDialog
        readonly property bool puk: page.lockNeeded === "sim-puk" || page.lockNeeded === "sim-puk2"
        title: puk ? i18n("Enter the SIM's PUK") : i18n("Enter the SIM's PIN")
        padding: 16
        preferredWidth: Kirigami.Units.gridUnit * 22
        standardButtons: Kirigami.Dialog.Cancel | Kirigami.Dialog.Ok
        onOpened: { pukField.text = ""; pinField.text = ""; }
        onAccepted: {
            const sim = String(page.generic.sim || "").split("/").pop();
            const args = ["-i", sim].concat(puk ? ["--puk=" + pukField.text, "--pin=" + pinField.text] : ["--pin=" + pinField.text]);
            host.runAsync("mmcli", args, (code, out, err) => { if (code !== 0) errorDialog.show(err || out); page.reload(); }, 30000);
        }
        Kirigami.FormLayout {
            QQC2.TextField { id: pukField; visible: pinDialog.puk; Kirigami.FormData.label: i18n("PUK:"); echoMode: TextInput.Password; inputMethodHints: Qt.ImhDigitsOnly }
            QQC2.TextField { id: pinField; Kirigami.FormData.label: pinDialog.puk ? i18n("New PIN:") : i18n("PIN:"); echoMode: TextInput.Password; inputMethodHints: Qt.ImhDigitsOnly }
        }
    }

    Kirigami.PromptDialog {
        id: errorDialog
        function show(text) { subtitle = text; open(); }
        title: i18n("Couldn't Make the Change")
        standardButtons: Kirigami.Dialog.Ok
    }
}
