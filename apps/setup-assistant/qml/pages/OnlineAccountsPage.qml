// SPDX-License-Identifier: GPL-3.0-or-later
// Online Accounts, in place of the Apple Account: pick the accounts to sign
// in to; KDE's Online Accounts opens for them at the first login.
import QtQuick
import ".."

Item {
    id: page
    signal next
    signal back
    anchors.fill: parent

    property var chosen: win.choices.onlineAccounts
    function toggle(key, on) {
        const list = chosen.filter(k => k !== key);
        if (on) list.push(key);
        chosen = list;
    }

    Panel {
        id: panel
        anchors.centerIn: parent
        icon: "cloud"
        iconSize: 86
        titleGap: 33
        title: qsTr("Sign In to Your Online Accounts")
        body: qsTr("Sign in to use your files, contacts and calendars from Google, Nextcloud and ownCloud.")
        secondaryText: qsTr("Set Up Later")
        onSecondary: { win.choose("onlineAccounts", []); page.next(); }
        onBack: page.back()
        onNext: { win.choose("onlineAccounts", page.chosen); page.next(); }

        Column {
            x: panel.column
            y: panel.contentTop + 12
            spacing: 12
            Repeater {
                model: [
                    { key: "google", name: qsTr("Google") },
                    { key: "nextcloud", name: qsTr("Nextcloud") },
                    { key: "owncloud", name: qsTr("ownCloud") }
                ]
                CheckBox {
                    required property var modelData
                    text: modelData.name
                    fontSize: 14
                    boxSize: 16
                    checked: page.chosen.indexOf(modelData.key) >= 0
                    onCheckedChanged: page.toggle(modelData.key, checked)
                }
            }
        }

        // Under it, as macOS: what happens to the data.
        Image {
            x: panel.column; y: footnote.y - 28
            width: 28; height: 22
            source: "../icons/privacy.svg"
            sourceSize: Qt.size(56, 44)
            fillMode: Image.PreserveAspectFit
        }
        Text {
            id: footnote
            x: panel.column
            anchors.bottom: parent.bottom
            anchors.bottomMargin: 71
            width: 460
            wrapMode: Text.Wrap
            lineHeight: 1.08
            text: qsTr("You'll be asked to sign in to the accounts you choose after you log in. Your passwords are kept on this computer, in your keyring.")
            font.family: Theme.font
            font.pixelSize: 11
            color: Theme.body
        }
    }
    Keys.onReturnPressed: panel.next()
    focus: true
}
