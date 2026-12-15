// SPDX-License-Identifier: GPL-3.0-or-later
// Wi-Fi, as on macOS Tahoe: the Wi-Fi card and switch, the network you're
// on (Details…), Known Networks with a ⋯ menu (Auto-Join, Network
// Settings, Forget), Other Networks, and Other… for a hidden network.
// Backed by Plasma's NetworkManager library, as the menu bar is, so
// passwords are asked for by Plasma's usual prompt.
// Left out: "Ask to join networks/hotspots" (NetworkManager joins known
// networks itself and has no personal-hotspot discovery).
import QtQuick
import QtQuick.Controls as QQC2
import QtQuick.Layouts
import org.kde.kirigami as Kirigami
import org.kde.plasma.networkmanagement as Network

SettingsPage {
    id: page
    title: i18n("Wi-Fi")

    Network.Handler { id: handler }
    Network.EnabledConnections { id: enabled }
    Network.NetworkModel { id: networks }
    // Keep the list fresh while the page is open, as macOS does.
    Timer { interval: 10000; repeat: true; triggeredOnStart: true; running: page.visible && enabled.wirelessEnabled; onTriggered: handler.requestScan() }

    // Autoconnect per saved network (nmcli), for the ⋯ menu's Auto-Join.
    property var autoJoin: ({})
    function readAutoJoin() {
        host.runAsync("nmcli", ["-t", "-f", "UUID,AUTOCONNECT", "connection", "show"], (code, out) => {
            const map = {};
            out.split("\n").forEach(l => { const [uuid, auto] = l.split(":"); if (uuid) map[uuid] = auto === "yes"; });
            autoJoin = map;
        });
    }
    Component.onCompleted: readAutoJoin()

    function signalIcon(strength) {
        return strength >= 75 ? "network-wireless-signal-excellent-symbolic"
             : strength >= 50 ? "network-wireless-signal-good-symbolic"
             : strength >= 25 ? "network-wireless-signal-ok-symbolic" : "network-wireless-signal-weak-symbolic";
    }

    // The model's Wi-Fi entries, sorted the way macOS lists them.
    Instantiator {
        id: wifiItems
        model: networks
        delegate: QtObject {
            required property var model
            readonly property var item: model
        }
        onObjectAdded: page.rebuild()
        onObjectRemoved: page.rebuild()
    }
    property var current: null
    property var known: []
    property var others: []
    property int revision: 0
    function rebuild() { rebuildTimer.restart(); }
    Timer {
        id: rebuildTimer; interval: 150
        onTriggered: {
            let cur = null; const k = [], o = [];
            for (let i = 0; i < wifiItems.count; ++i) {
                const m = wifiItems.objectAt(i) && wifiItems.objectAt(i).item;
                if (!m || m.Type !== Network.Enums.Wireless || m.Duplicate) continue;
                const entry = {
                    name: m.Name || m.Ssid || "", ssid: m.Ssid, connectionPath: m.ConnectionPath, devicePath: m.DevicePath,
                    specificPath: m.SpecificPath, uuid: m.Uuid, signal: m.Signal || 0,
                    secured: m.SecurityType !== undefined && m.SecurityType !== Network.Enums.NoneSecurity,
                    state: m.ConnectionState, inRange: !!m.SpecificPath, deviceName: m.DeviceName,
                };
                if (entry.state === Network.Enums.Activated || entry.state === Network.Enums.Activating) cur = entry;
                else if (entry.connectionPath) k.push(entry);
                else o.push(entry);
            }
            k.sort((a, b) => (b.inRange - a.inRange) || a.name.localeCompare(b.name));
            o.sort((a, b) => b.signal - a.signal);
            page.current = cur; page.known = k; page.others = o;
        }
    }
    Connections { target: networks; function onDataChanged() { page.rebuild(); } }
    function activate(entry) {
        if (entry.connectionPath) handler.activateConnection(entry.connectionPath, entry.devicePath, entry.specificPath);
        else handler.addAndActivateConnection(entry.devicePath, entry.specificPath);
    }

    // ---- Wi-Fi card ---------------------------------------------------------------------------------------
    SettingsGroup {
        SettingsRow {
            label: i18n("Wi-Fi")
            description: i18n("Set up Wi-Fi to wirelessly connect your computer to the internet. Turn on Wi-Fi, then choose a network to join.")
            avatarIcon: "network-wireless-symbolic"
            separator: !!page.current && enabled.wirelessEnabled
            MacSwitch {
                checked: enabled.wirelessEnabled
                onToggled: handler.enableWireless(checked)
            }
        }
        SettingsRow {
            visible: !!page.current && enabled.wirelessEnabled
            label: page.current ? page.current.name : ""
            description: page.current && page.current.state === Network.Enums.Activating ? i18n("Connecting…") : i18n("Connected")
            dot: page.current && page.current.state === Network.Enums.Activating ? "#ffcc00" : "#34c759"
            separator: false
            RowLayout {
                spacing: 10
                Kirigami.Icon { visible: !!page.current && page.current.secured; implicitWidth: 14; implicitHeight: 14; source: "object-locked-symbolic"; opacity: 0.7 }
                Kirigami.Icon { implicitWidth: 16; implicitHeight: 16; source: page.signalIcon(page.current ? page.current.signal : 0) }
                QQC2.Button {
                    text: i18n("Details…")
                    onClicked: applicationWindow().openSubpage("NetworkServicePage.qml", page.current.name,
                        { uuid: page.current.uuid, device: page.current.deviceName, kind: "wifi" })
                }
            }
        }
    }

    // ---- Known Networks ---------------------------------------------------------------------------------
    SettingsGroup {
        visible: enabled.wirelessEnabled && page.known.length > 0
        title: i18n("Known Networks")
        Repeater {
            model: page.known
            delegate: NetworkRow { last: index === page.known.length - 1 }
        }
    }

    // ---- Other Networks ---------------------------------------------------------------------------------
    SettingsGroup {
        visible: enabled.wirelessEnabled
        title: i18n("Other Networks")
        Repeater {
            model: page.others
            delegate: NetworkRow { last: false }
        }
        Item {
            Layout.fillWidth: true
            implicitHeight: 44
            QQC2.BusyIndicator {
                anchors.left: parent.left; anchors.leftMargin: 10
                anchors.verticalCenter: parent.verticalCenter
                width: 22; height: 22
                running: handler.scanning; visible: running
            }
            QQC2.Button {
                anchors.right: parent.right; anchors.rightMargin: 12
                anchors.verticalCenter: parent.verticalCenter
                text: i18n("Other…")
                onClicked: hiddenDialog.open()
            }
        }
    }

    // One network: name, lock, signal, and a ⋯ menu for saved ones.
    component NetworkRow: QQC2.ItemDelegate {
        id: row
        required property var modelData
        required property int index
        property bool last: false
        Layout.fillWidth: true
        implicitHeight: 40
        leftPadding: 14; rightPadding: 12
        enabled: modelData.inRange || !!modelData.connectionPath
        onClicked: if (modelData.inRange) page.activate(modelData)
        background: Rectangle {
            color: Kirigami.Theme.textColor
            opacity: row.down ? 0.10 : row.hovered ? 0.05 : 0
            Rectangle {
                visible: !row.last
                anchors.bottom: parent.bottom
                anchors.left: parent.left; anchors.leftMargin: 14
                anchors.right: parent.right; anchors.rightMargin: 12
                height: 1
                color: Qt.rgba(0.5, 0.5, 0.5, 0.18)
            }
        }
        contentItem: RowLayout {
            spacing: 10
            QQC2.Label { Layout.fillWidth: true; text: row.modelData.name; elide: Text.ElideRight; opacity: row.modelData.inRange ? 1 : 0.5 }
            Kirigami.Icon { visible: row.modelData.secured; implicitWidth: 14; implicitHeight: 14; source: "object-locked-symbolic"; opacity: 0.7 }
            Kirigami.Icon { visible: row.modelData.inRange; implicitWidth: 16; implicitHeight: 16; source: page.signalIcon(row.modelData.signal) }
            QQC2.ToolButton {
                visible: !!row.modelData.connectionPath
                icon.name: "overflow-menu"
                display: QQC2.AbstractButton.IconOnly
                implicitWidth: 26; implicitHeight: 26
                onClicked: menu.popup(this, 0, height)
                QQC2.Menu {
                    id: menu
                    QQC2.MenuItem {
                        text: i18n("Auto-Join")
                        checkable: true
                        checked: page.autoJoin[row.modelData.uuid] !== false
                        onTriggered: host.runAsync("nmcli", ["connection", "modify", row.modelData.uuid, "connection.autoconnect", checked ? "yes" : "no"], () => page.readAutoJoin())
                    }
                    QQC2.MenuItem {
                        text: i18n("Network Settings…")
                        onTriggered: applicationWindow().openSubpage("NetworkServicePage.qml", row.modelData.name,
                            { uuid: row.modelData.uuid, device: row.modelData.deviceName, kind: "wifi" })
                    }
                    QQC2.MenuSeparator {}
                    QQC2.MenuItem {
                        text: i18n("Forget This Network…")
                        onTriggered: { forgetDialog.entry = row.modelData; forgetDialog.open(); }
                    }
                }
            }
        }
    }

    Kirigami.PromptDialog {
        id: forgetDialog
        property var entry: null
        title: i18n("Forget “%1”?", entry ? entry.name : "")
        subtitle: i18n("Your computer will no longer join this network automatically, and its password is removed.")
        standardButtons: Kirigami.Dialog.Cancel
        customFooterActions: Kirigami.Action {
            text: i18n("Forget")
            onTriggered: { handler.removeConnection(forgetDialog.entry.connectionPath); forgetDialog.close(); }
        }
    }

    // ---- Other…: a hidden network ----------------------------------------------------------------------
    Kirigami.Dialog {
        id: hiddenDialog
        title: i18n("Find and join a Wi-Fi network")
        padding: 20
        preferredWidth: Kirigami.Units.gridUnit * 22
        standardButtons: Kirigami.Dialog.Cancel | Kirigami.Dialog.Ok
        onOpened: { ssidField.text = ""; passField.text = ""; securityBox.currentIndex = 1; ssidField.forceActiveFocus(); }
        Component.onCompleted: standardButton(Kirigami.Dialog.Ok).enabled = Qt.binding(() => ssidField.text.length > 0 && (securityBox.currentIndex === 0 || passField.text.length >= 8))
        onAccepted: {
            const args = ["device", "wifi", "connect", ssidField.text, "hidden", "yes"];
            if (securityBox.currentIndex === 1) args.push("password", passField.text);
            host.runAsync("nmcli", args, (code, out, err) => { if (code !== 0) errorDialog.show(err || out); });
        }
        Kirigami.FormLayout {
            QQC2.TextField { id: ssidField; Kirigami.FormData.label: i18n("Network Name:") }
            MacComboBox { id: securityBox; Kirigami.FormData.label: i18n("Security:"); model: [i18n("None"), i18n("WPA/WPA2/WPA3 Personal")] }
            QQC2.TextField { id: passField; visible: securityBox.currentIndex === 1; Kirigami.FormData.label: i18n("Password:"); echoMode: TextInput.Password }
        }
    }
    Kirigami.PromptDialog {
        id: errorDialog
        function show(text) { subtitle = text; open(); }
        title: i18n("Couldn't Join the Network")
        standardButtons: Kirigami.Dialog.Ok
    }
}
