// SPDX-License-Identifier: GPL-3.0-or-later
// MangoOS: the cellular menu, built like Tahoe's Wi-Fi menu (WifiView.qml,
// whose parts it uses): Cellular Data and its switch; the modem's
// connections (each an APN profile), the one in use marked, a click
// connecting or disconnecting; and Cellular Settings…, which opens System
// Settings > Network > WWAN (APN profiles, roaming, Low Data Mode, the SIM).
import QtQuick
import QtQuick.Layouts
import QtQuick.Controls as QQC
import org.kde.kirigami as Kirigami
import org.kde.plasma.networkmanagement as Network
import org.kde.plasma.plasma5support as Support
import "../../../org.kde.mac-tahoe-liquid-kde.controlcenter/contents/ui"

Page {
    id: view
    title: ""
    spacing: 4
    Layout.preferredWidth: 280
    property string error: ""
    readonly property bool dataOn: wireless.wwanEnabled && wireless.wwanHwEnabled
    readonly property url symbol: Qt.resolvedUrl("cellular.svg")

    Network.EnabledConnections { id: wireless }
    Network.Handler {
        id: handler
        onConnectionActivationFailed: (path, message) => view.error = message
    }
    Network.NetworkModel { id: links }
    Network.AppletProxyModel { id: available; sourceModel: links }

    function activate(link) {
        error = "";
        if (link.ConnectionState === Network.Enums.Activated)
            handler.deactivateConnection(link.ConnectionPath, link.DevicePath);
        else if (link.ConnectionPath)
            handler.activateConnection(link.ConnectionPath, link.DevicePath, link.SpecificPath);
    }

    MacSwitchHeader {
        objectName: "cellularToggle"
        text: i18n("Cellular Data")
        checked: wireless.wwanEnabled
        enabled: wireless.wwanHwEnabled
        onClicked: handler.enableWwan(!wireless.wwanEnabled)
    }
    StatusMenuDivider {}
    WrappedStatusLabel {
        Layout.fillWidth: true; Layout.leftMargin: 6; Layout.rightMargin: 6; Layout.topMargin: 4; Layout.bottomMargin: 4
        visible: !view.dataOn
        plainText: !wireless.wwanHwEnabled ? i18n("Cellular is blocked by the hardware switch") : i18n("Cellular Data is off")
        opacity: view.Window.window?.fixedForeground?.a ? 1 : 0.65
    }
    ColumnLayout {
        id: rows
        visible: view.dataOn
        spacing: 4
        Layout.fillWidth: true
        ControlLabel {
            text: i18n("Cellular Networks")
            font.weight: Font.DemiBold
            font.pixelSize: 12
            opacity: view.Window.window?.fixedForeground?.a ? 1 : 0.6
            Layout.leftMargin: 6; Layout.rightMargin: 6; Layout.topMargin: 4; Layout.bottomMargin: 4
        }
        Repeater {
            model: available
            delegate: Loader {
                id: entry
                required property var model
                Layout.fillWidth: true
                active: (model.Type === Network.Enums.Gsm || model.Type === Network.Enums.Cdma) && !!model.ConnectionPath
                visible: active
                sourceComponent: StatusMenuRow {
                    text: entry.model.Name || i18n("Cellular")
                    detail: entry.model.ConnectionState === Network.Enums.Activated ? i18n("Connected") : ""
                    symbol: view.symbol
                    selected: entry.model.ConnectionState === Network.Enums.Activated
                    busy: entry.model.ConnectionState === Network.Enums.Activating
                    enabled: !busy
                    onClicked: view.activate(entry.model)
                }
            }
        }
        WrappedStatusLabel {
            Layout.fillWidth: true; Layout.leftMargin: 6; Layout.rightMargin: 6
            visible: !Array.from(rows.children).some(c => c.active === true)
            plainText: i18n("No APN set up. Add one in Cellular Settings.")
            opacity: 0.65
        }
    }
    WrappedStatusLabel { Layout.fillWidth: true; Layout.leftMargin: 6; Layout.rightMargin: 6; Layout.topMargin: 4; Layout.bottomMargin: 4; visible: view.error.length > 0; plainText: view.error }
    StatusMenuDivider {}
    QQC.Button {
        Layout.fillWidth: true
        flat: true
        font: Qt.font({family: "SF Pro Text", pixelSize: 13})
        text: i18n("Cellular Settings…")
        implicitHeight: 36
        leftPadding: 6; rightPadding: 6
        background: Rectangle { radius: 8; color: Kirigami.Theme.textColor; opacity: parent.hovered || parent.activeFocus ? 0.10 : 0 }
        contentItem: ControlLabel { text: parent.text; verticalAlignment: Text.AlignVCenter }
        onClicked: runner.connectSource("systemsettings network/wwan")
    }
    Support.DataSource {
        id: runner
        engine: "executable"
        onNewData: (sourceName, data) => disconnectSource(sourceName)
    }
}
