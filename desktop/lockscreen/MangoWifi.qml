// SPDX-License-Identifier: GPL-3.0-or-later
// The lock screen's Wi-Fi (or wired) status, top right, as on macOS. In a
// file of its own so a missing network module only hides this icon.
import QtQuick
import org.kde.kirigami as Kirigami
import org.kde.plasma.networkmanagement as PlasmaNM

Kirigami.Icon {
    PlasmaNM.NetworkStatus { id: status }
    readonly property bool online: status.activeConnections !== "" && !/disconnected|not connected/i.test(status.activeConnections)
    readonly property bool wired: /wired|ethernet/i.test(status.activeConnections)
    visible: online
    source: wired ? "network-wired-symbolic" : "network-wireless-signal-excellent-symbolic"
    color: "white"
    isMask: true
}
