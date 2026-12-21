// SPDX-License-Identifier: GPL-3.0-or-later
// Users & Groups, as on macOS Tahoe: the people with accounts and the
// groups people made, each with an ⓘ sheet; Add Group… and Add User…;
// automatic login. Accounts go through AccountsService and groups through
// groupadd/gpasswd, so the system asks for an administrator's password.
// Left out: Guest User (no guest account on Linux) and Network account
// server (no directory service).
import QtQuick
import QtQuick.Controls as QQC2
import QtQuick.Dialogs
import QtQuick.Layouts
import org.kde.kirigami as Kirigami

SettingsPage {
    id: page
    title: i18n("Users & Groups")

    property var people: []
    property var teams: []
    property string autoLogin: ""
    readonly property string autoLoginFile: "/etc/plasmalogin.conf.d/zz-mangoos-autologin.conf"
    function reload() {
        people = host.users();
        teams = host.groups();
        // Ours first, then Plasma Login's own setting.
        const ours = host.runText("sh", ["-c", "sed -n 's/^User=//p' " + autoLoginFile + " 2>/dev/null"]).trim();
        autoLogin = ours || host.runText("kreadconfig6", ["--file", "/etc/plasmalogin.conf", "--group", "Autologin", "--key", "User"]).trim();
    }
    Component.onCompleted: reload()

    function person(name) { return people.find(p => p.userName === name) || null; }
    function displayName(p) { return p.realName || p.userName; }
    function adminCount() { return people.filter(p => p.admin).length; }
    // Short names for accounts and groups: "Sales Department" -> "sales-department".
    function shortName(text) {
        return text.trim().toLowerCase().normalize("NFD").replace(/[̀-ͯ]/g, "")
            .replace(/[^a-z0-9_-]+/g, "-").replace(/^[-0-9]+|-+$/g, "").slice(0, 32);
    }
    // Run as administrator (the system asks for the password).
    function asAdmin(script, args, then) {
        host.runAsync("pkexec", ["sh", "-c", script, "sh"].concat(args), (code, out, err) => {
            if (code !== 0 && code !== 126 && code !== 127) errorDialog.show(err || out);
            reload();
            if (then) then(code === 0);
        });
    }
    function accounts(path, method, args, then) {
        host.accounts(path, method, args, (ok, error, result) => {
            // Cancelling the password prompt isn't an error worth showing.
            if (!ok && error && !/dismissed|cancel|not authorized/i.test(error)) errorDialog.show(error);
            reload();
            if (then) then(ok, result);
        });
    }
    function setAutoLogin(userName) {
        asAdmin('f="$1"; if [ -z "$2" ]; then rm -f "$f"; else mkdir -p "$(dirname "$f")" && printf "[Autologin]\\nUser=%s\\nSession=plasma.desktop\\n" "$2" > "$f"; fi',
                [autoLoginFile, userName],
                // Back to the real choice: a cancelled password leaves it unchanged.
                () => autoBox.currentIndex = Qt.binding(() => Math.max(0, autoBox.names.indexOf(page.autoLogin))));
    }

    // ---- People and groups ---------------------------------------------------------------------------
    SettingsGroup {
        Repeater {
            model: page.people
            delegate: SettingsRow {
                required property var modelData
                required property int index
                separator: index < page.people.length - 1 || page.teams.length > 0
                label: page.displayName(modelData)
                description: modelData.admin ? i18n("Admin") : i18n("Standard")
                avatar: modelData.icon
                avatarName: page.displayName(modelData)
                QQC2.ToolButton {
                    icon.name: "info-symbolic"
                    display: QQC2.AbstractButton.IconOnly
                    text: i18n("Details")
                    onClicked: userDialog.edit(modelData)
                }
            }
        }
        Repeater {
            model: page.teams
            delegate: SettingsRow {
                required property var modelData
                required property int index
                separator: index < page.teams.length - 1
                label: modelData.name
                description: i18np("Group · %1 member", "Group · %1 members", modelData.members.length)
                avatarIcon: "system-users-symbolic"
                QQC2.ToolButton {
                    icon.name: "info-symbolic"
                    display: QQC2.AbstractButton.IconOnly
                    text: i18n("Details")
                    onClicked: groupDialog.edit(modelData)
                }
            }
        }
    }
    RowLayout {
        Layout.fillWidth: true
        Layout.topMargin: 2
        spacing: 8
        Item { Layout.fillWidth: true }
        QQC2.Button { text: i18n("Add Group…"); onClicked: groupDialog.edit(null) }
        QQC2.Button { text: i18n("Add User…"); onClicked: addUserDialog.open() }
    }

    // ---- Login ---------------------------------------------------------------------------------------
    SettingsGroup {
        Layout.topMargin: 12
        SettingsRow {
            label: i18n("Automatically log in as")
            separator: false
            MacComboBox {
                id: autoBox
                implicitWidth: 150
                readonly property var names: [""].concat(page.people.map(p => p.userName))
                model: [i18n("Off")].concat(page.people.map(p => page.displayName(p)))
                currentIndex: Math.max(0, names.indexOf(page.autoLogin))
                onActivated: if (names[currentIndex] !== page.autoLogin) page.setAutoLogin(names[currentIndex])
            }
        }
    }

    // ---- A person's details (ⓘ) ---------------------------------------------------------------------
    Kirigami.Dialog {
        id: userDialog
        property var who: null
        function edit(p) { who = p; nameField.text = page.displayName(p); adminSwitch.checked = p.admin; open(); }
        title: ""
        showCloseButton: false
        padding: 20
        preferredWidth: Kirigami.Units.gridUnit * 25
        ColumnLayout {
            spacing: 14
            // Picture and name, as at the top of macOS's sheet.
            ColumnLayout {
                Layout.alignment: Qt.AlignHCenter
                spacing: 6
                QQC2.AbstractButton {
                    Layout.alignment: Qt.AlignHCenter
                    implicitWidth: 72; implicitHeight: 72
                    hoverEnabled: true
                    onClicked: pictureDialog.open()
                    contentItem: Kirigami.Avatar {
                        source: userDialog.who ? userDialog.who.icon : ""
                        name: userDialog.who ? page.displayName(userDialog.who) : ""
                    }
                    QQC2.Label {
                        anchors.bottom: parent.bottom; anchors.horizontalCenter: parent.horizontalCenter
                        anchors.bottomMargin: 6
                        visible: parent.hovered
                        text: i18n("Edit"); color: "white"
                        font.pointSize: Kirigami.Theme.smallFont.pointSize
                        style: Text.Outline; styleColor: Qt.rgba(0, 0, 0, 0.4)
                    }
                }
                QQC2.Label {
                    Layout.alignment: Qt.AlignHCenter
                    text: userDialog.who ? userDialog.who.userName : ""
                    opacity: 0.55
                }
            }
            SettingsGroup {
                SettingsRow {
                    label: i18n("Name")
                    QQC2.TextField { id: nameField; implicitWidth: 200; horizontalAlignment: Text.AlignRight }
                }
                SettingsRow {
                    readonly property bool onlyAdmin: !!userDialog.who && userDialog.who.admin && page.adminCount() <= 1
                    label: i18n("Allow this user to administer this computer")
                    description: onlyAdmin ? i18n("This is the only administrator, so it stays one.") : ""
                    MacSwitch {
                        id: adminSwitch
                        // Someone must stay an administrator.
                        onToggled: if (!checked && parent.parent.onlyAdmin) checked = true
                    }
                }
                SettingsRow {
                    label: i18n("Password")
                    separator: false
                    QQC2.Button {
                        text: userDialog.who && userDialog.who.current ? i18n("Change…") : i18n("Reset…")
                        onClicked: passwordDialog.ask(userDialog.who)
                    }
                }
            }
        }
        footer: RowLayout {
            spacing: 8
            QQC2.Button {
                Layout.margins: 14; Layout.rightMargin: 0
                text: i18n("Delete User…")
                enabled: !!userDialog.who && !userDialog.who.current
                onClicked: { deleteDialog.who = userDialog.who; userDialog.close(); deleteDialog.open(); }
            }
            Item { Layout.fillWidth: true }
            QQC2.Button { Layout.topMargin: 14; Layout.bottomMargin: 14; text: i18n("Cancel"); onClicked: userDialog.close() }
            QQC2.Button {
                Layout.margins: 14; Layout.leftMargin: 0
                text: i18n("OK")
                highlighted: true
                onClicked: {
                    const p = userDialog.who;
                    const name = nameField.text.trim();
                    if (name && name !== page.displayName(p)) page.accounts(p.path, "SetRealName", [name]);
                    if (adminSwitch.checked !== p.admin) page.accounts(p.path, "SetAccountType", [adminSwitch.checked ? 1 : 0]);
                    userDialog.close();
                }
            }
        }
    }
    FileDialog {
        id: pictureDialog
        title: i18n("Choose a Picture")
        nameFilters: [i18n("Pictures (*.png *.jpg *.jpeg *.webp)")]
        onAccepted: page.accounts(userDialog.who.path, "SetIconFile", [decodeURIComponent(String(selectedFile).replace("file://", ""))],
                                  () => userDialog.who = page.person(userDialog.who.userName))
    }

    // ---- Change or reset a password -------------------------------------------------------------------
    Kirigami.Dialog {
        id: passwordDialog
        property var who: null
        function ask(p) { who = p; newPass.text = ""; verifyPass.text = ""; hintField.text = ""; open(); }
        title: who && who.current ? i18n("Change Password") : i18n("Reset Password for “%1”", who ? page.displayName(who) : "")
        padding: 20
        preferredWidth: Kirigami.Units.gridUnit * 22
        standardButtons: Kirigami.Dialog.Cancel | Kirigami.Dialog.Ok
        Component.onCompleted: standardButton(Kirigami.Dialog.Ok).enabled = Qt.binding(() => newPass.text.length > 0 && newPass.text === verifyPass.text)
        onAccepted: page.accounts(who.path, "SetPassword", [host.hashPassword(newPass.text), hintField.text.trim()])
        Kirigami.FormLayout {
            QQC2.TextField { id: newPass; Kirigami.FormData.label: i18n("New password:"); echoMode: TextInput.Password }
            QQC2.TextField { id: verifyPass; Kirigami.FormData.label: i18n("Verify:"); echoMode: TextInput.Password }
            QQC2.TextField { id: hintField; Kirigami.FormData.label: i18n("Password hint:"); placeholderText: i18n("Recommended") }
        }
    }

    // ---- Add User… -------------------------------------------------------------------------------------
    Kirigami.Dialog {
        id: addUserDialog
        title: i18n("New User")
        padding: 20
        preferredWidth: Kirigami.Units.gridUnit * 24
        standardButtons: Kirigami.Dialog.Cancel | Kirigami.Dialog.Ok
        property bool accountEdited: false
        onOpened: { kindBox.currentIndex = 0; fullName.text = ""; account.text = ""; pass1.text = ""; pass2.text = ""; hint.text = ""; accountEdited = false; fullName.forceActiveFocus(); }
        readonly property bool valid: fullName.text.trim().length > 0 && /^[a-z_][a-z0-9_-]*$/.test(account.text)
                                      && !page.person(account.text) && pass1.text.length > 0 && pass1.text === pass2.text
        Component.onCompleted: standardButton(Kirigami.Dialog.Ok).enabled = Qt.binding(() => valid)
        onAccepted: {
            const name = account.text, real = fullName.text.trim(), hash = host.hashPassword(pass1.text), tip = hint.text.trim();
            page.accounts("", "CreateUser", [name, real, kindBox.currentIndex === 1 ? 1 : 0], (ok, path) => {
                if (ok && path) page.accounts(path, "SetPassword", [hash, tip]);
            });
        }
        Kirigami.FormLayout {
            MacComboBox {
                id: kindBox
                Kirigami.FormData.label: i18n("New account:")
                model: [i18n("Standard"), i18n("Administrator")]
            }
            QQC2.TextField {
                id: fullName
                Kirigami.FormData.label: i18n("Full name:")
                onTextEdited: if (!addUserDialog.accountEdited) account.text = page.shortName(text)
            }
            QQC2.TextField {
                id: account
                Kirigami.FormData.label: i18n("Account name:")
                onTextEdited: addUserDialog.accountEdited = true
            }
            QQC2.Label {
                visible: account.text.length > 0 && (!/^[a-z_][a-z0-9_-]*$/.test(account.text) || !!page.person(account.text))
                text: page.person(account.text) ? i18n("That account name is taken.") : i18n("Use lowercase letters, numbers and dashes.")
                color: Kirigami.Theme.negativeTextColor
                font.pointSize: Kirigami.Theme.smallFont.pointSize
            }
            QQC2.TextField { id: pass1; Kirigami.FormData.label: i18n("Password:"); echoMode: TextInput.Password }
            QQC2.TextField { id: pass2; Kirigami.FormData.label: i18n("Verify:"); echoMode: TextInput.Password }
            QQC2.TextField { id: hint; Kirigami.FormData.label: i18n("Password hint:"); placeholderText: i18n("Recommended") }
        }
    }

    // ---- Delete a user ---------------------------------------------------------------------------------
    Kirigami.Dialog {
        id: deleteDialog
        property var who: null
        title: i18n("Delete “%1”?", who ? page.displayName(who) : "")
        padding: 20
        preferredWidth: Kirigami.Units.gridUnit * 22
        standardButtons: Kirigami.Dialog.Cancel
        customFooterActions: Kirigami.Action {
            text: i18n("Delete User")
            icon.name: "edit-delete"
            onTriggered: { page.accounts("", "DeleteUser", [deleteDialog.who.uid, removeHome.checked]); deleteDialog.close(); }
        }
        ColumnLayout {
            QQC2.Label {
                Layout.fillWidth: true
                wrapMode: Text.Wrap
                text: i18n("The account is removed and its owner can no longer log in.")
            }
            QQC2.CheckBox { id: removeHome; checked: false; text: i18n("Also delete the home folder and everything in it") }
        }
    }

    // ---- A group (Add Group… or ⓘ) -----------------------------------------------------------------
    Kirigami.Dialog {
        id: groupDialog
        property var team: null
        property var chosen: ({})
        function edit(g) {
            team = g;
            groupName.text = g ? g.name : "";
            const c = {};
            (g ? g.members : []).forEach(m => c[m] = true);
            chosen = c;
            open();
            if (!g) groupName.forceActiveFocus();
        }
        title: ""
        showCloseButton: false
        padding: 20
        preferredWidth: Kirigami.Units.gridUnit * 25
        readonly property string id_: team ? team.name : page.shortName(groupName.text)
        ColumnLayout {
            spacing: 10
            SettingsGroup {
                SettingsRow {
                    label: i18n("Group name")
                    separator: false
                    QQC2.Label { visible: !!groupDialog.team; text: groupDialog.team ? groupDialog.team.name : "" }
                    QQC2.TextField {
                        id: groupName
                        visible: !groupDialog.team
                        implicitWidth: 200
                        horizontalAlignment: Text.AlignRight
                        placeholderText: i18n("Required")
                    }
                }
            }
            QQC2.Label {
                visible: !groupDialog.team && groupName.text.length > 0
                text: i18n("Saved as “%1”", groupDialog.id_)
                opacity: 0.55
                font.pointSize: Kirigami.Theme.smallFont.pointSize
            }
            QQC2.Label { Layout.topMargin: 6; text: i18n("User Members"); font.weight: Font.DemiBold }
            SettingsGroup {
                Repeater {
                    model: page.people
                    delegate: SettingsRow {
                        required property var modelData
                        required property int index
                        separator: index < page.people.length - 1
                        label: page.displayName(modelData)
                        description: modelData.admin ? i18n("Admin") : i18n("Standard")
                        avatar: modelData.icon
                        avatarName: page.displayName(modelData)
                        MacSwitch {
                            checked: !!groupDialog.chosen[modelData.userName]
                            onToggled: { const c = Object.assign({}, groupDialog.chosen); c[modelData.userName] = checked; groupDialog.chosen = c; }
                        }
                    }
                }
            }
        }
        footer: RowLayout {
            spacing: 8
            QQC2.Button {
                Layout.margins: 14; Layout.rightMargin: 0
                visible: !!groupDialog.team
                text: i18n("Delete Group…")
                onClicked: { page.asAdmin('groupdel -- "$1"', [groupDialog.team.name]); groupDialog.close(); }
            }
            Item { Layout.fillWidth: true }
            QQC2.Button { Layout.topMargin: 14; Layout.bottomMargin: 14; text: i18n("Cancel"); onClicked: groupDialog.close() }
            QQC2.Button {
                Layout.margins: 14; Layout.leftMargin: 0
                text: i18n("OK")
                highlighted: true
                enabled: /^[a-z_][a-z0-9_-]*$/.test(groupDialog.id_)
                         && (!!groupDialog.team || !page.teams.some(t => t.name === groupDialog.id_))
                onClicked: {
                    const members = Object.keys(groupDialog.chosen).filter(k => groupDialog.chosen[k]).join(",");
                    if (groupDialog.team)
                        page.asAdmin('gpasswd -M "$2" -- "$1" >/dev/null', [groupDialog.id_, members]);
                    else
                        page.asAdmin('groupadd -- "$1" && gpasswd -M "$2" -- "$1" >/dev/null', [groupDialog.id_, members]);
                    groupDialog.close();
                }
            }
        }
    }

    Kirigami.Dialog {
        id: errorDialog
        property string message
        function show(text) { message = text; open(); }
        title: i18n("Couldn't Make the Change")
        padding: 20
        preferredWidth: Kirigami.Units.gridUnit * 22
        standardButtons: Kirigami.Dialog.Ok
        QQC2.Label { text: errorDialog.message; wrapMode: Text.Wrap; Layout.fillWidth: true }
    }
}
