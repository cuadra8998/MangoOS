// SPDX-License-Identifier: GPL-3.0-or-later
// The Wi-Fi password prompt (macOS 26): the Wi-Fi icon, "The Wi-Fi network
// “Name” requires a WPA2 password.", a password field (and a user name for
// a work network), Show password, Join (default) and Cancel. A wrong
// password asks again, saying so. Shown when NetworkManager asks
// (wifi/main.cpp); an overlay over the whole screen, like Not Responding,
// taking clicks only on the alert; held and dragged, it moves.
import QtQuick
import QtQuick.Window
import QtQuick.Controls as QQC2
import org.kde.kirigami as Kirigami
import org.kde.layershell as LayerShell
import org.kde.mac.tahoe.launcher as NativeGlass

Window {
    id: win
    title: qsTr("Wi-Fi")
    color: "transparent"
    width: Screen.width
    height: Screen.height
    visible: false
    LayerShell.Window.scope: "mangoos-alert"
    LayerShell.Window.layer: LayerShell.Window.LayerOverlay
    LayerShell.Window.anchors: LayerShell.Window.AnchorTop | LayerShell.Window.AnchorBottom
                               | LayerShell.Window.AnchorLeft | LayerShell.Window.AnchorRight
    LayerShell.Window.exclusionZone: -1
    LayerShell.Window.keyboardInteractivity: LayerShell.Window.KeyboardInteractivityExclusive
    LayerShell.Window.activateOnShow: true

    property int requestId: -1
    property string networkName
    property string kind: "wpa"
    property bool wrong: false
    readonly property bool enterprise: kind === "enterprise"
    readonly property bool ready: (!enterprise || user.text !== "")
        && (kind === "wpa" ? password.text.length >= 8 : password.text.length > 0)

    function ask(id, name, how, again) {
        requestId = id; networkName = name; kind = how; wrong = again;
        password.text = "";
        alert.checked = false;
        alert.x = Math.round((win.width - alert.width) / 2);
        alert.y = Math.round(win.height * 0.28);
        visible = true;
        requestActivate();
        (enterprise && user.text === "" ? user : password).forceActiveFocus();
    }
    function done() {
        visible = false;
        password.text = "";
        requestId = -1;
        if (testMode) Qt.quit();
    }
    function join() {
        if (!ready) return;
        network.answer(requestId, password.text, user.text);
        done();
    }
    function cancel() {
        network.cancel(requestId);
        done();
    }

    Connections {
        target: network
        function onPasswordRequested(id, name, how, again) {
            // One at a time: a newer request replaces the one on screen.
            if (win.requestId >= 0 && win.requestId !== id) network.cancel(win.requestId);
            win.ask(id, name, how, again);
        }
        function onRequestCancelled(id) { if (id === win.requestId) { win.visible = false; win.requestId = -1; } }
    }

    NativeGlass.ControlGlass {
        window: win
        maskWindow: true
        surfaces: [{ x: alert.x, y: alert.y, width: alert.width, height: alert.height, radius: 26 }]
    }

    component Field: QQC2.TextField {
        width: parent ? parent.width : 0
        height: 24
        font.pixelSize: 13
        color: alert.ink
        placeholderTextColor: Qt.rgba(alert.ink.r, alert.ink.g, alert.ink.b, 0.35)
        selectionColor: alert.accent
        selectedTextColor: "white"
        leftPadding: 7; rightPadding: 7; topPadding: 0; bottomPadding: 0
        verticalAlignment: TextInput.AlignVCenter
        background: Rectangle {
            radius: 6
            color: alert.dark ? Qt.rgba(1, 1, 1, 0.08) : Qt.rgba(1, 1, 1, 0.75)
            border.width: 1
            border.color: alert.dark ? Qt.rgba(1, 1, 1, 0.14) : Qt.rgba(0, 0, 0, 0.12)
            // The focus ring: the accent, outside the field.
            Rectangle {
                anchors.fill: parent
                anchors.margins: -3
                radius: 9
                color: "transparent"
                border.width: 3
                border.color: Qt.rgba(alert.accent.r, alert.accent.g, alert.accent.b, 0.55)
                visible: parent.parent.activeFocus
            }
        }
        Keys.onReturnPressed: win.join()
        Keys.onEnterPressed: win.join()
        Keys.onEscapePressed: win.cancel()
    }

    MacAlert {
        id: alert
        width: implicitWidth
        height: implicitHeight
        icon: "wifi-radar"
        title: win.enterprise ? qsTr("The Wi-Fi network “%1” requires WPA2 enterprise credentials.").arg(win.networkName)
             : win.kind === "wep" ? qsTr("The Wi-Fi network “%1” requires a WEP password.").arg(win.networkName)
             : qsTr("The Wi-Fi network “%1” requires a WPA2 password.").arg(win.networkName)
        message: win.wrong ? qsTr("The password is incorrect. Try again.") : ""
        checkText: qsTr("Show password")
        buttons: [{ text: qsTr("Join"), primary: true }, { text: qsTr("Cancel") }]
        onClicked: index => index === 0 ? win.join() : win.cancel()
        onDragged: (dx, dy) => {
            x = Math.max(0, Math.min(win.width - width, x + dx));
            y = Math.max(0, Math.min(win.height - height, y + dy));
        }
        fields: [
            Field { id: user; visible: win.enterprise; placeholderText: qsTr("Username") },
            Field { id: password; placeholderText: qsTr("Password"); echoMode: alert.checked ? TextInput.Normal : TextInput.Password }
        ]
    }
}
