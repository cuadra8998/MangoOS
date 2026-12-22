// SPDX-License-Identifier: GPL-3.0-or-later
// Bluetooth, as on macOS Tahoe: the Bluetooth card and switch, "This
// computer is discoverable as … while Bluetooth Settings is open", My
// Devices (Connected · battery, ⓘ for details), and Nearby Devices with
// Connect. Backed by BlueZ through KDE's library, as the menu bar is;
// pairing codes are asked for by Plasma's Bluetooth prompt.
import QtQuick
import QtQuick.Controls as QQC2
import QtQuick.Layouts
import org.kde.kirigami as Kirigami
import org.kde.bluezqt as BluezQt

SettingsPage {
    id: page
    title: i18n("Bluetooth")

    readonly property var manager: BluezQt.Manager
    readonly property var adapter: manager.usableAdapter || (manager.adapters.length ? manager.adapters[0] : null)
    readonly property bool powered: manager.bluetoothOperational && !manager.bluetoothBlocked
    readonly property bool hasAdapter: manager.operational && manager.adapters.length > 0

    function setPowered(on) {
        if (on) manager.bluetoothBlocked = false;
        for (const a of manager.adapters) a.powered = on;
        if (!on) manager.bluetoothBlocked = true;
    }

    // Discoverable and searching while the page is open, as on macOS.
    property bool wasDiscoverable: false
    function startLooking() {
        if (!adapter || !powered) return;
        wasDiscoverable = adapter.discoverable;
        adapter.discoverable = true;
        if (!adapter.discovering) adapter.startDiscovery();
    }
    function stopLooking() {
        if (!adapter) return;
        if (adapter.discovering) adapter.stopDiscovery();
        adapter.discoverable = wasDiscoverable;
    }
    onVisibleChanged: visible ? startLooking() : stopLooking()
    onPoweredChanged: if (powered && visible) startLooking()
    Component.onCompleted: startLooking()
    Component.onDestruction: stopLooking()

    // Devices, refreshed as BlueZ reports changes.
    property int revision: 0
    Connections { target: page.manager; function onDeviceAdded() { page.revision++; } function onDeviceRemoved() { page.revision++; } function onDeviceChanged() { page.revision++; } }
    Timer { interval: 2000; repeat: true; running: page.visible; onTriggered: page.revision++ }
    readonly property var mine: { revision; return manager.devices.filter(d => d.paired).sort((a, b) => (b.connected - a.connected) || a.name.localeCompare(b.name)); }
    readonly property var nearby: { revision; return manager.devices.filter(d => !d.paired && d.name && d.name !== d.address.replace(/:/g, "-")).sort((a, b) => (b.rssi || -999) - (a.rssi || -999)); }

    function status(d) {
        if (!d.connected) return i18n("Not Connected");
        return d.battery ? i18n("Connected · %1%", d.battery.percentage) : i18n("Connected");
    }
    // A device that doesn't say what it is gets macOS's blue Bluetooth tile.
    function iconFor(d) { return d.icon && d.icon !== "preferences-system-bluetooth" ? d.icon : "network-bluetooth-symbolic"; }

    // ---- Bluetooth card --------------------------------------------------------------------------------
    SettingsGroup {
        SettingsRow {
            label: i18n("Bluetooth")
            description: i18n("Connect to accessories you can use for activities such as streaming music, typing, and gaming.")
            avatarIcon: "network-bluetooth-symbolic"
            separator: page.powered && !!page.adapter
            controlAtTop: true
            MacSwitch {
                enabled: page.hasAdapter
                checked: page.powered
                onToggled: page.setPowered(checked)
            }
        }
        QQC2.Label {
            visible: page.powered && !!page.adapter
            Layout.fillWidth: true
            Layout.margins: 14
            Layout.topMargin: 8
            wrapMode: Text.Wrap
            opacity: 0.6
            font.pointSize: Kirigami.Theme.smallFont.pointSize
            text: i18n("This computer is discoverable as “%1” while Bluetooth Settings is open.", page.adapter ? page.adapter.name : "")
        }
        QQC2.Label {
            visible: !page.hasAdapter
            Layout.fillWidth: true
            Layout.margins: 14
            opacity: 0.6
            text: i18n("No Bluetooth adapter found.")
        }
    }

    // ---- My Devices -----------------------------------------------------------------------------------
    SettingsGroup {
        visible: page.powered && page.mine.length > 0
        title: i18n("My Devices")
        Repeater {
            model: page.mine
            delegate: SettingsRow {
                id: mineRow
                required property var modelData
                required property int index
                separator: index < page.mine.length - 1
                label: modelData.name
                description: page.status(modelData)
                avatarIcon: page.iconFor(modelData)
                RowLayout {
                    spacing: 6
                    QQC2.Button {
                        visible: !mineRow.modelData.connected
                        text: i18n("Connect")
                        onClicked: mineRow.modelData.connectToDevice()
                    }
                    QQC2.ToolButton {
                        icon.name: "info-symbolic"
                        display: QQC2.AbstractButton.IconOnly
                        text: i18n("Details")
                        onClicked: { info.device = mineRow.modelData; info.open(); }
                    }
                }
            }
        }
    }

    // ---- Nearby Devices --------------------------------------------------------------------------------
    RowLayout {
        visible: page.powered
        Layout.fillWidth: true
        Layout.topMargin: 12
        Layout.leftMargin: 4
        QQC2.Label { text: i18n("Nearby Devices"); font.weight: Font.DemiBold; Layout.fillWidth: true }
        QQC2.BusyIndicator { implicitWidth: 18; implicitHeight: 18; running: !!page.adapter && page.adapter.discovering; visible: running }
    }
    SettingsGroup {
        visible: page.powered
        Repeater {
            model: page.nearby
            delegate: SettingsRow {
                id: nearRow
                required property var modelData
                required property int index
                separator: index < page.nearby.length - 1
                label: modelData.name
                avatarIcon: page.iconFor(modelData)
                property bool pairing: false
                // macOS 26 shows Connect only on the row under the pointer.
                controlOnHover: !pairing
                QQC2.Button {
                    text: nearRow.pairing ? i18n("Connecting…") : i18n("Connect")
                    enabled: !nearRow.pairing
                    onClicked: {
                        nearRow.pairing = true;
                        const device = nearRow.modelData;
                        const call = device.pair();
                        call.finished.connect(() => { nearRow.pairing = false; if (!call.error) { device.trusted = true; device.connectToDevice(); } });
                    }
                }
            }
        }
        QQC2.Label {
            visible: page.nearby.length === 0
            Layout.fillWidth: true
            Layout.margins: 14
            opacity: 0.55
            text: i18n("Looking for devices…")
        }
    }

    // ---- Device details (ⓘ) ----------------------------------------------------------------------------
    Kirigami.Dialog {
        id: info
        property var device: null
        title: ""
        showCloseButton: false
        padding: 16
        preferredWidth: Kirigami.Units.gridUnit * 24
        onOpened: nameField.text = device ? device.name : ""
        SettingsGroup {
            SettingsRow {
                label: i18n("Name")
                QQC2.TextField { id: nameField; implicitWidth: 200; horizontalAlignment: Text.AlignRight }
            }
            SettingsRow { label: i18n("Device Type"); QQC2.Label { text: info.device ? info.device.icon.replace(/-/g, " ").replace(/^./, c => c.toUpperCase()) : ""; opacity: 0.6 } }
            SettingsRow { label: i18n("Address"); QQC2.Label { text: info.device ? info.device.address : ""; opacity: 0.6 } }
            SettingsRow {
                visible: !!info.device && !!info.device.battery
                label: i18n("Battery")
                QQC2.Label { text: info.device && info.device.battery ? info.device.battery.percentage + "%" : ""; opacity: 0.6 }
            }
            SettingsRow {
                label: i18n("Connect automatically")
                description: i18n("Let this device connect to this computer on its own")
                separator: false
                MacSwitch {
                    checked: !!info.device && info.device.trusted
                    onToggled: info.device.trusted = checked
                }
            }
        }
        footer: RowLayout {
            spacing: 8
            QQC2.Button {
                Layout.margins: 14; Layout.rightMargin: 0
                text: i18n("Forget This Device…")
                onClicked: { forget.device = info.device; info.close(); forget.open(); }
            }
            QQC2.Button {
                Layout.topMargin: 14; Layout.bottomMargin: 14
                text: info.device && info.device.connected ? i18n("Disconnect") : i18n("Connect")
                onClicked: info.device.connected ? info.device.disconnectFromDevice() : info.device.connectToDevice()
            }
            Item { Layout.fillWidth: true }
            QQC2.Button {
                Layout.margins: 14; Layout.leftMargin: 0
                text: i18n("Done")
                highlighted: true
                onClicked: {
                    const name = nameField.text.trim();
                    if (name && name !== info.device.name) info.device.name = name;
                    info.close();
                }
            }
        }
    }
    Kirigami.PromptDialog {
        id: forget
        property var device: null
        title: i18n("Forget “%1”?", device ? device.name : "")
        subtitle: i18n("You'll need to pair it again to use it with this computer.")
        standardButtons: Kirigami.Dialog.Cancel
        customFooterActions: Kirigami.Action {
            text: i18n("Forget Device")
            onTriggered: { forget.device.adapter.removeDevice(forget.device); forget.close(); }
        }
    }
}
