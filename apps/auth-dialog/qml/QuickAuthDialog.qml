/*
    MangoOS password dialog - macOS 26's authentication sheet, for Plasma's
    polkit agent (it replaces the agent's own qrc:/qml/QuickAuthDialog.qml and
    keeps its interface: the properties, signals and functions the agent's
    C++ uses).

    Measured from macOS 26 (dark, 2x): a 260 x 316 pt panel with 22 pt
    corners; the padlock (64 pt) with the asking app's badge; the title in
    bold; the request and "Enter the password for the user ... to allow
    this." in 13 pt on 16 pt lines; a 25 pt password field with a 3 pt focus
    ring; Cancel and OK as 28 pt pills, 6 pt apart; 16 pt from the panel's
    edges to the field and buttons, 22 pt to the text. A wrong password
    shakes it, as on macOS. KWin draws the window's rounded corners and glass.
    The focus ring and OK follow the colour scheme's accent.

    FingerID (MangoOS's Touch ID): when the login rules ask the fingerprint
    reader first, the agent passes on its "Place your finger..." and the sheet
    becomes macOS's Touch ID sheet: the fingerprint with the asking app's
    badge, "FingerID or enter your password to allow this.", and Use
    Password... over Cancel. A finger that doesn't match shakes it. Use
    Password... leaves a note for the login rules (AuthHelper) and starts the
    request again, which then asks for the password.

    Based on polkit-kde-agent-1's QuickAuthDialog.qml:
    SPDX-FileCopyrightText: 2021 Aleix Pol Gonzalez <aleixpol@kde.org>
    SPDX-FileCopyrightText: 2023 Devin Lin <devin@kde.org>
    SPDX-FileCopyrightText: 2026 MangoOS contributors
    SPDX-License-Identifier: GPL-2.0-or-later
*/

import QtQuick
import QtQuick.Layouts
import QtQuick.Controls as QQC2
import org.kde.kirigami 2.19 as Kirigami
import org.kde.polkitkde 1.0
import org.mangoos.auth 1.0

Window {
    id: root
    title: i18n("Authentication Required")
    flags: Qt.Dialog | Qt.FramelessWindowHint
    color: "transparent"

    // ---- The agent's interface (QuickAuthDialog.cpp) ----
    property alias password: passwordField.text
    property int inlineMessageType: 0
    property string inlineMessageText: ""
    property var inlineMessageIcon
    property alias identitiesModel: identities.model
    property alias identitiesCurrentIndex: identities.currentIndex
    property alias selectedIdentity: identities.currentValue
    property bool waitingForAuthentication: false
    property string mainText
    property string subtitle
    property string descriptionString
    property string descriptionActionId
    property string descriptionVendorName
    property string descriptionVendorUrl

    signal accept()
    signal reject()
    signal userSelected()

    onSelectedIdentityChanged: userSelected()

    // ---- FingerID ----
    // "password" or "finger": what this request is waiting for.
    property string mode: "password"
    readonly property bool finger: mode === "finger"
    onInlineMessageTextChanged: {
        const text = String(inlineMessageText);
        if (inlineMessageType !== 3 && /finger/i.test(text)) {
            mode = "finger";
        } else if (inlineMessageType === 3 && finger && text !== "") {
            shake.start();   // "Failed to match fingerprint"
        }
    }
    function usePassword() {
        AuthHelper.usePasswordOnce();
        mode = "password";
        // The agent starts the request again for the same person.
        root.userSelected();
        passwordField.forceActiveFocus();
    }
    onAccept: {
        waitingForAuthentication = true;
        if (passwordField.text !== "") passwordField.enabled = false;
    }

    function rejectPassword() {
        passwordField.clear();
        passwordField.enabled = true;
        passwordField.forceActiveFocus();
        waitingForAuthentication = false;
        shake.start();
    }
    // macOS says nothing: the sheet shakes and the field empties.
    function authenticationFailure() { rejectPassword(); }
    function request() {
        // The reader gave up (or was skipped): now it's the password.
        if (finger) {
            mode = "password";
            passwordField.forceActiveFocus();
            return;
        }
        if (passwordField.text !== "" && waitingForAuthentication) rejectPassword();
    }

    // A macOS 26 pill button (OK, Cancel, Use Password...).
    component Pill: QQC2.AbstractButton {
        id: pill
        property bool prominent: false
        Layout.fillWidth: true
        Layout.preferredWidth: 1
        implicitHeight: 28
        font.pixelSize: 13
        contentItem: Text {
            text: pill.text
            font: pill.font
            color: pill.prominent ? "white" : root.ink
            horizontalAlignment: Text.AlignHCenter
            verticalAlignment: Text.AlignVCenter
        }
        background: Rectangle {
            radius: height / 2
            color: pill.prominent ? root.accent
                 : (root.dark ? Qt.rgba(1, 1, 1, 0.13) : Qt.rgba(0, 0, 0, 0.08))
            Rectangle {
                anchors.fill: parent
                radius: parent.radius
                color: pill.down ? Qt.rgba(0, 0, 0, 0.15) : "transparent"
            }
        }
    }

    // ---- Look ----
    readonly property bool dark: Kirigami.ColorUtils.brightnessForColor(Kirigami.Theme.backgroundColor) === Kirigami.ColorUtils.Dark
    readonly property color ink: Kirigami.Theme.textColor
    readonly property color accent: Kirigami.Theme.highlightColor
    readonly property color sheet: dark ? Qt.rgba(0.11, 0.11, 0.10, 1) : Qt.rgba(0.93, 0.93, 0.93, 1)
    readonly property string userName: {
        const id = String(selectedIdentity || "");
        return id.startsWith("unix-user:") ? id.slice(10) : (identities.currentDisplay || id);
    }
    // The title is what asks; the request below says what for.
    readonly property string asking: descriptionString !== "" ? descriptionString : i18n("Authentication Required")

    // The window is the sheet: KWin rounds its corners, draws its glass and
    // outline, as for every window.
    readonly property int sheetWidth: 260
    readonly property int sheetHeight: Math.ceil(column.implicitHeight + 18 + 15.5)
    width: sheetWidth
    height: sheetHeight
    minimumWidth: sheetWidth; maximumWidth: sheetWidth
    minimumHeight: sheetHeight; maximumHeight: sheetHeight

    onActiveChanged: if (active) passwordField.forceActiveFocus()
    onVisibleChanged: {
        if (visible) passwordField.forceActiveFocus();
        else root.reject();
    }

    Shortcut { sequences: [StandardKey.Cancel]; onActivated: root.reject() }

    // Kept for the agent: who is asked for (several admins: a link to switch).
    SwitchButton {
        id: identities
        visible: false
    }

    Rectangle {
        id: panel
        anchors.fill: parent
        color: root.sheet
        SequentialAnimation {
            id: shake
            // macOS: three quick swings, settling back.
            NumberAnimation { target: shakeShift; property: "x"; to: -12; duration: 50; easing.type: Easing.OutSine }
            NumberAnimation { target: shakeShift; property: "x"; to: 12; duration: 80; easing.type: Easing.InOutSine }
            NumberAnimation { target: shakeShift; property: "x"; to: -9; duration: 80; easing.type: Easing.InOutSine }
            NumberAnimation { target: shakeShift; property: "x"; to: 6; duration: 70; easing.type: Easing.InOutSine }
            NumberAnimation { target: shakeShift; property: "x"; to: 0; duration: 60; easing.type: Easing.OutSine }
        }

        ColumnLayout {
            id: column
            transform: Translate { id: shakeShift }
            x: 16
            y: 18
            width: parent.width - 32
            spacing: 0

            // The padlock, with what asks as its badge.
            Item {
                Layout.leftMargin: 6
                implicitWidth: 64
                implicitHeight: 64
                Image {
                    anchors.fill: parent
                    visible: !root.finger
                    source: "qrc:/mangoos-auth/padlock.svg"
                    sourceSize: Qt.size(128, 128)
                    smooth: true
                }
                // FingerID: a white disc with the fingerprint (pink in light
                // mode, grey in dark, as macOS draws Touch ID).
                Rectangle {
                    anchors.fill: parent
                    visible: root.finger
                    radius: width / 2
                    gradient: Gradient {
                        GradientStop { position: 0; color: "#ffffff" }
                        GradientStop { position: 1; color: "#e6e6e8" }
                    }
                    border.width: root.dark ? 0 : 1
                    border.color: Qt.rgba(0, 0, 0, 0.1)
                    Kirigami.Icon {
                        anchors.centerIn: parent
                        width: 54; height: 54
                        source: "qrc:/mangoos-auth/fingerprint.svg"
                        isMask: true
                        color: root.dark ? "#8e8e93" : "#e5335f"
                    }
                }
                Kirigami.Icon {
                    width: 30
                    height: 30
                    x: 37
                    y: 34
                    source: "preferences-system"
                }
            }

            Text {
                Layout.topMargin: 18
                Layout.leftMargin: 6
                Layout.rightMargin: 6
                Layout.fillWidth: true
                text: root.asking
                color: root.ink
                font.pixelSize: 13
                font.weight: Font.Bold
                lineHeightMode: Text.FixedHeight
                lineHeight: 16
                wrapMode: Text.Wrap
            }

            Text {
                Layout.topMargin: 16
                Layout.leftMargin: 6
                Layout.rightMargin: 6
                Layout.fillWidth: true
                text: root.mainText + "\n\n" + (root.finger ? i18n("FingerID or enter your password to allow this.")
                                                             : i18n("Enter the password for the user “%1” to allow this.", root.userName))
                color: root.ink
                font.pixelSize: 13
                lineHeightMode: Text.FixedHeight
                lineHeight: 16
                wrapMode: Text.Wrap
            }

            // What the agent has to say (a fingerprint reader, say); macOS
            // shows no error text, the sheet shakes instead.
            Text {
                Layout.topMargin: 8
                Layout.leftMargin: 6
                Layout.fillWidth: true
                visible: root.inlineMessageText !== "" && root.inlineMessageType !== 3 && !root.finger
                text: root.inlineMessageText
                color: Qt.alpha(root.ink, 0.6)
                font.pixelSize: 11
                wrapMode: Text.Wrap
            }

            QQC2.TextField {
                id: passwordField
                visible: !root.finger
                Layout.topMargin: 17
                Layout.fillWidth: true
                implicitHeight: 25
                echoMode: TextInput.Password
                placeholderText: i18n("Password")
                placeholderTextColor: Qt.alpha(root.ink, 0.4)
                color: root.ink
                selectionColor: root.accent
                font.pixelSize: 13
                leftPadding: 8
                rightPadding: 8
                topPadding: 0
                bottomPadding: 0
                verticalAlignment: TextInput.AlignVCenter
                onAccepted: root.accept()
                background: Item {
                    // The focus ring: 3 pt of the accent, outside the field.
                    Rectangle {
                        anchors.fill: parent
                        anchors.margins: -3.5
                        radius: 9.5
                        color: "transparent"
                        border.width: 3.5
                        border.color: Qt.alpha(root.accent, 0.55)
                        visible: passwordField.activeFocus
                    }
                    Rectangle {
                        anchors.fill: parent
                        radius: 6
                        color: root.dark ? Qt.rgba(1, 1, 1, 0.07) : Qt.rgba(1, 1, 1, 0.9)
                        border.width: 1
                        border.color: root.dark ? Qt.rgba(1, 1, 1, 0.08) : Qt.rgba(0, 0, 0, 0.12)
                    }
                }
            }

            // FingerID: Use Password... over Cancel, full width.
            ColumnLayout {
                visible: root.finger
                Layout.topMargin: 17
                Layout.fillWidth: true
                spacing: 8
                Pill {
                    prominent: true
                    text: i18n("Use Password…")
                    onClicked: root.usePassword()
                }
                Pill {
                    text: i18n("Cancel")
                    onClicked: root.reject()
                }
            }

            RowLayout {
                visible: !root.finger
                Layout.topMargin: 16.5
                Layout.fillWidth: true
                spacing: 6

                Pill {
                    text: i18n("Cancel")
                    onClicked: root.reject()
                }
                Pill {
                    prominent: true
                    text: i18n("OK")
                    onClicked: root.accept()
                }
            }
        }
    }
}
