// SPDX-License-Identifier: GPL-3.0-or-later
// Create a Computer Account: a picture, the names, the password and a hint.
// The account name follows the full name until it's typed in itself.
import QtQuick
import QtQuick.Effects
import ".."

Item {
    id: page
    signal next
    signal back
    anchors.fill: parent

    property bool accountEdited: false
    property string avatar: win.choices.avatar !== "" ? win.choices.avatar : (setup.avatars.length > 0 ? setup.avatars[0] : "")
    // The pictures in the row: the chosen one first, then the rest.
    readonly property var row: [avatar].concat(setup.avatars.filter(a => a !== avatar)).slice(0, 5)

    readonly property string problem: {
        if (fullName.text.trim() === "") return "";
        if (accountName.text === "") return qsTr("Enter an account name.");
        if (!/^[a-z_][a-z0-9_-]*$/.test(accountName.text)) return qsTr("Account names use lowercase letters and numbers only.");
        if (setup.accountNameTaken(accountName.text)) return qsTr("This account name is already in use.");
        if (password.text !== "" && verify.text !== "" && password.text !== verify.text) return qsTr("The passwords don't match.");
        return "";
    }
    readonly property bool complete: fullName.text.trim() !== "" && accountName.text !== "" && password.text !== ""
                                     && password.text === verify.text && problem === ""

    Panel {
        id: panel
        anchors.centerIn: parent
        title: qsTr("Create a Computer Account")
        body: qsTr("The password you create here will be used to log in to this computer.")
        primaryEnabled: page.complete
        onBack: page.back()
        onNext: {
            win.choose("fullName", fullName.text.trim());
            win.choose("accountName", accountName.text);
            win.choose("password", password.text);
            win.choose("hint", hint.text);
            win.choose("avatar", page.avatar);
            win.choose("autoLogin", autoLogin.checked);
            page.next();
        }

        // The pictures: + to choose another, then five to pick from.
        Row {
            x: panel.column
            y: 175
            spacing: 25
            Rectangle {
                width: 56; height: 56; radius: 28
                color: plus.pressed ? (Theme.dark ? "#4a4a4a" : "#d5d5d5") : (Theme.dark ? "#3a3a3a" : "#e5e5e5")
                Rectangle { anchors.centerIn: parent; width: 20; height: 2.6; radius: 1.3; color: Theme.dark ? "#cfcfcf" : "#6b6b6b" }
                Rectangle { anchors.centerIn: parent; width: 2.6; height: 20; radius: 1.3; color: Theme.dark ? "#cfcfcf" : "#6b6b6b" }
                TapHandler { id: plus; onTapped: picker.open = !picker.open }
            }
            Repeater {
                model: page.row
                Item {
                    id: pic
                    required property string modelData
                    required property int index
                    width: 56; height: 56
                    Rectangle {
                        visible: pic.modelData === page.avatar
                        anchors.fill: parent; anchors.margins: -4
                        radius: width / 2
                        color: "transparent"
                        border.color: "#2f7ff0"; border.width: 3.5
                    }
                    Image {
                        id: face
                        anchors.fill: parent
                        source: pic.modelData
                        sourceSize: Qt.size(112, 112)
                        fillMode: Image.PreserveAspectCrop
                        visible: false
                    }
                    Rectangle { id: round; anchors.fill: parent; radius: 28; visible: false; layer.enabled: true }
                    MultiEffect { anchors.fill: parent; source: face; maskEnabled: true; maskSource: round }
                    TapHandler { onTapped: page.avatar = pic.modelData }
                }
            }
        }

        Field {
            id: fullName
            x: panel.column; y: 250; width: 456
            placeholderText: qsTr("Full Name")
            focus: true
            onTextChanged: if (!page.accountEdited) accountName.text = setup.accountNameFor(text)
            KeyNavigation.tab: accountName
        }
        Field {
            id: accountName
            x: panel.column; y: 285; width: 456
            placeholderText: qsTr("Account Name")
            invalid: page.problem !== "" && page.problem.indexOf("password") < 0 && text !== ""
            onTextEdited: page.accountEdited = text !== ""
            KeyNavigation.tab: password
        }
        Text {
            x: panel.column; y: 315
            text: page.problem !== "" ? page.problem : qsTr("This will be the name of your home folder.")
            font.family: Theme.font
            font.pixelSize: 11
            color: page.problem !== "" ? "#e0443e" : Theme.body
        }
        Field {
            id: password
            x: panel.column; y: 355; width: 226
            placeholderText: qsTr("Password")
            echoMode: TextInput.Password
            KeyNavigation.tab: verify
        }
        Field {
            id: verify
            x: panel.column + 230; y: 355; width: 226
            placeholderText: qsTr("Verify Password")
            echoMode: TextInput.Password
            invalid: password.text !== "" && text !== "" && text !== password.text
            KeyNavigation.tab: hint
        }
        Field {
            id: hint
            x: panel.column; y: 390; width: 456
            placeholderText: qsTr("Hint (Optional)")
        }
        CheckBox {
            id: autoLogin
            x: panel.column; y: 425
            text: qsTr("Log in automatically when this computer starts")
        }

        // Every picture, and the initials, to choose from.
        Rectangle {
            id: picker
            property bool open: false
            visible: open
            x: panel.column - 10; y: 238
            width: 476; height: 214
            radius: 12
            color: Theme.dark ? "#2a2a2a" : "#f6f6f6"
            border.color: Theme.dark ? Qt.rgba(1, 1, 1, 0.12) : Qt.rgba(0, 0, 0, 0.12)
            GridView {
                anchors.fill: parent
                anchors.margins: 12
                cellWidth: 56; cellHeight: 56
                clip: true
                model: setup.avatars
                delegate: Item {
                    required property string modelData
                    width: 56; height: 56
                    Image {
                        anchors.centerIn: parent
                        width: 46; height: 46
                        source: parent.modelData
                        sourceSize: Qt.size(92, 92)
                    }
                    TapHandler { onTapped: { page.avatar = parent.modelData; picker.open = false; } }
                }
            }
        }
    }
    Keys.onReturnPressed: if (page.complete) panel.next()
}
