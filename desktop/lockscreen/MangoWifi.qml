// SPDX-License-Identifier: GPL-3.0-or-later
// The lock and login screens' Wi-Fi status, top right: the menu bar's own
// Wi-Fi symbols (the Tahoe control center's), full or with dimmed arcs for
// a weaker signal, in white. Wired shows the theme's network icon. In a
// file of its own so a missing network module only hides this icon.
import QtQuick
import org.kde.kirigami as Kirigami
import org.kde.plasma.networkmanagement as PlasmaNM

Kirigami.Icon {
    id: wifi
    property color ink: Qt.rgba(1, 1, 1, 0.9)
    PlasmaNM.NetworkStatus { id: status }
    PlasmaNM.NetworkModel { id: networks }
    readonly property bool online: status.activeConnections !== "" && !/disconnected|not connected/i.test(status.activeConnections)
    readonly property bool wired: /wired|ethernet/i.test(status.activeConnections)
    // The connected Wi-Fi's signal, 0-100 (100 if it can't be read).
    // NetworkManager's types: activated is 2, wireless 14.
    readonly property int signal: {
        try {
            for (let i = 0; i < networks.count; ++i) {
                const idx = networks.index(i, 0);
                if (networks.data(idx, PlasmaNM.NetworkModel.ConnectionStateRole) === 2
                        && networks.data(idx, PlasmaNM.NetworkModel.TypeRole) === 14)
                    return networks.data(idx, PlasmaNM.NetworkModel.SignalRole) || 100;
            }
        } catch (e) {}
        return 100;
    }
    // As the menu bar picks them (patches.py, "Wi-Fi signal bars").
    readonly property string symbols: "file:///usr/share/plasma/plasmoids/org.kde.mac-tahoe-liquid-kde.controlcenter/contents/ui/symbols/"
    visible: online
    source: wired ? "network-wired-symbolic"
        : symbols + "mttkde-control-wifi" + (signal < 34 ? "-1" : signal < 67 ? "-2" : "") + ".svg"
    color: ink
    isMask: true
}
