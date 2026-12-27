// SPDX-License-Identifier: GPL-3.0-or-later
// Recovery's Wi-Fi password prompt: a network chosen in the Wi-Fi menu that
// needs a password asks for it here (NetworkManager asks Recovery: see
// src/networkagent.cpp), as macOS asks: "The Wi-Fi network “Name” requires
// a WPA2 password." with a password field, Show password, Cancel and Join.
// A wrong password asks again. MangoOS's alert panel (Alert, MacAlert), with
// its text fields.
import QtQuick
import QtQuick.Controls as QQC2
import org.kde.kirigami as Kirigami
import ".."

Alert {
    id: prompt
    property int requestId: -1
    property string networkName   // (not "network": that's the agent)
    property string kind: "wpa"      // "wpa", "wep" or "enterprise"
    property bool wrong: false
    readonly property bool enterprise: kind === "enterprise"
    // WPA passwords are 8 to 63 characters; the others just not empty.
    readonly property bool ready: (!enterprise || user.text !== "")
        && (kind === "wpa" ? password.text.length >= 8 : password.text.length > 0)

    title: enterprise ? qsTr("The Wi-Fi network “%1” requires WPA2 enterprise credentials.").arg(networkName)
         : kind === "wep" ? qsTr("The Wi-Fi network “%1” requires a WEP password.").arg(networkName)
         : qsTr("The Wi-Fi network “%1” requires a WPA2 password.").arg(networkName)
    text: wrong ? qsTr("The password is incorrect. Try again.") : ""
    checkText: qsTr("Show password")
    buttons: [{ text: qsTr("Join"), primary: true }, { text: qsTr("Cancel") }]

    function ask(id, name, how, again) {
        requestId = id;
        networkName = name;
        kind = how;
        wrong = again;
        password.text = "";
        checked = false;
        open();
        (enterprise && user.text === "" ? user : password).forceActiveFocus();
    }
    function join() {
        if (!ready) return;
        close();
        network.answer(requestId, password.text, user.text);
        password.text = "";
        requestId = -1;
    }
    onChosen: index => {
        if (index === 0) { join(); return; }
        close();
        network.cancel(requestId);
        password.text = "";
        requestId = -1;
    }

    component Field: QQC2.TextField {
        width: parent ? parent.width : 0
        height: 24
        font.pixelSize: 13
        color: "white"
        placeholderTextColor: Qt.rgba(1, 1, 1, 0.35)
        selectionColor: Kirigami.Theme.highlightColor
        selectedTextColor: "white"
        leftPadding: 7; rightPadding: 7; topPadding: 0; bottomPadding: 0
        verticalAlignment: TextInput.AlignVCenter
        background: Rectangle {
            radius: 6
            color: Qt.rgba(1, 1, 1, 0.08)
            border.width: 1
            border.color: Qt.rgba(1, 1, 1, 0.14)
            // The focus ring: the accent, outside the field.
            Rectangle {
                anchors.fill: parent
                anchors.margins: -3
                radius: 9
                color: "transparent"
                border.width: 3
                border.color: Qt.rgba(Kirigami.Theme.highlightColor.r, Kirigami.Theme.highlightColor.g, Kirigami.Theme.highlightColor.b, 0.55)   // the accent, as Join
                visible: parent.parent.activeFocus
            }
        }
        Keys.onReturnPressed: prompt.join()
        Keys.onEnterPressed: prompt.join()
        Keys.onEscapePressed: prompt.chosen(1)
    }

    fields: [
        Field {
            id: user
            visible: prompt.enterprise
            placeholderText: qsTr("Username")
        },
        Field {
            id: password
            placeholderText: qsTr("Password")
            echoMode: prompt.checked ? TextInput.Normal : TextInput.Password
        }
    ]

    Connections {
        target: network
        function onPasswordRequested(id, name, how, again) { prompt.ask(id, name, how, again); }
        function onRequestCancelled(id) { if (id === prompt.requestId) { prompt.close(); prompt.requestId = -1; } }
    }
}
