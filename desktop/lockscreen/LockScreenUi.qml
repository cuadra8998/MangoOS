/*
    MangoOS lock screen: macOS 26's, built on Plasma's lock screen (which
    keeps doing the unlocking: kscreenlocker's authenticator, PAM).

    As on macOS 26 (measured at 2306 x 1500):
      - the wallpaper, clear (no blur, no dimming);
      - the date (~3.6% of the height) and the Liquid Glass clock (digits
        ~10% tall) centred near the top, the clock's middle at ~19%;
      - top right: the keyboard layout, the battery, Wi-Fi, and power
        (Restart, Shut Down);
      - low in the middle: the picture (~5% across, centred at ~85%), the
        name in bold under it, and "FingerID or Enter Password" (or "Enter
        Password") in small see-through text;
      - typing (or a click) turns that line into the password pill, with an
        arrow once there's something to send; a wrong password shakes it
        and empties it, with no message, as on macOS;
      - a fingerprint that doesn't match says so for a moment, and shakes.
    FingerID works whenever the screen is on: the fingerprint is tried
    alongside the password (kde-fingerprint), and can be turned off in
    System Settings > FingerID & Password.

    Replaces Plasma's LockScreenUi.qml (build/lockscreen-patch.py); keeps
    the lock screen's settings (config.xml): the clock style and weight,
    the picture and name, the message, and media controls.

    Based on Plasma's LockScreenUi.qml:
    SPDX-FileCopyrightText: 2014 Aleix Pol Gonzalez <aleixpol@blue-systems.com>
    SPDX-FileCopyrightText: 2026 Kristen McWilliam <kristen@kde.org>
    SPDX-FileCopyrightText: 2026 MangoOS contributors
    SPDX-License-Identifier: GPL-2.0-or-later
*/

pragma ComponentBehavior: Bound

import QtQml
import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import Qt5Compat.GraphicalEffects

import org.kde.plasma.components as PlasmaComponents3
import org.kde.plasma.private.accessibility
import org.kde.plasma.workspace.components as PW
import org.kde.plasma.workspace.keyboardlayout as Keyboards
import org.kde.plasma.private.keyboardindicator as KeyboardIndicator
import org.kde.kirigami as Kirigami
import org.kde.kscreenlocker as ScreenLocker
import org.kde.ki18n

import org.kde.plasma.private.sessions
import org.kde.breeze.components

Item {
    id: lockScreenUi

    // Set from the chosen authenticator (Plasma's AuthenticatorModel).
    property bool expectingPrompt: false
    property bool showPrompt: false
    property bool passwordInputVisible: true
    property string pendingPassword

    // Scales off the screen's height, as macOS's lock screen does.
    readonly property real unit: height / 1500

    readonly property bool fingerprint: (authenticator.authenticatorTypes & ScreenLocker.Authenticator.Fingerprint) !== 0
    // A message to show in place of the hint for a moment (caps lock is
    // shown while it's on).
    property string flash: ""

    function handleMessage(msg) {
        if (!msg) return;
        root.notification = msg;
        lockScreenRoot.uiVisible = true;
    }

    Kirigami.Theme.inherit: false
    Kirigami.Theme.colorSet: Kirigami.Theme.Complementary

    Connections {
        target: authenticator
        function onFailed(kind) {
            if (kind != 0) // the fingerprint (noninteractive): see onNoninteractiveError
                return;
            // macOS: no message; the pill shakes and empties.
            root.clearPassword();
            authenticator.startAuthenticating();
            shake.restart();
        }
        function onSucceeded() {
            authenticator.stopAuthenticating();
            // An account without a password: macOS shows the picture and
            // unlocks with a click; so does this.
            if (lockScreenUi.expectingPrompt && !authenticator.hadPrompt) {
                noPassword.visible = true;
                return;
            }
            Qt.quit();
        }
        function onInfoMessageChanged() { if (lockScreenUi.showPrompt) lockScreenUi.handleMessage(authenticator.infoMessage); }
        function onErrorMessageChanged() { lockScreenUi.handleMessage(authenticator.errorMessage); }
        function onPromptForSecretChanged() { passwordBox.forceActiveFocus(); }
        function onNoninteractiveError(kind, which) {
            if (kind & ScreenLocker.Authenticator.Fingerprint) {
                lockScreenUi.flash = which.errorMessage || i18n("Try Again");
                flashTimer.restart();
                shake.restart();
            }
        }
        function onPamTimeoutChanged() {
            if (!authenticator.pamTimeout && lockScreenUi.pendingPassword.length > 0) {
                authenticator.respond(lockScreenUi.pendingPassword);
                lockScreenUi.pendingPassword = "";
                passwordBox.enabled = true;
            }
        }
    }
    Timer { id: flashTimer; interval: 2200; onTriggered: lockScreenUi.flash = "" }
    // Messages (a PAM notice, say) show in place of the hint for a while.
    Connections {
        target: root
        function onNotificationChanged() { if (root.notification !== "") notificationTimer.restart(); }
    }
    Timer { id: notificationTimer; interval: 4000; onTriggered: root.notification = "" }

    SessionManagement { id: sessionManagement }
    AccessibilityStatus { id: accessibilityStatus }
    KeyboardIndicator.KeyState { id: capsLockState; key: Qt.Key_CapsLock }
    Connections {
        target: sessionManagement
        function onAboutToSuspend() { root.clearPassword(); }
    }
    Connections {
        target: root
        function onClearPassword() {
            passwordBox.text = "";
            passwordBox.text = Qt.binding(() => PasswordSync.password);
            passwordBox.forceActiveFocus();
        }
        function onNotificationRepeated() { shake.restart(); }
    }

    function send() {
        const password = passwordBox.text;
        if (password.length === 0) return;
        if (authenticator.pamTimeout) {
            lockScreenUi.pendingPassword = password;
            passwordBox.enabled = false;
        } else {
            authenticator.respond(password);
        }
    }

    // Which authenticator (password, smart card...): Plasma lets you pick
    // when there are several; the chosen one decides whether a password is
    // asked for. Shown under the pill only when there's a choice.
    Repeater {
        id: authenticators
        model: ScreenLocker.AuthenticatorModel
        delegate: Item {
            required property int type
            required property string iconName
            required property bool passwordField
            required property bool expectingPrompt
            required property string tooltip
            required property bool showPrompt
            required property bool functional
            readonly property bool chosen: authenticator.authenticator === type
            function choose() {
                authenticator.authenticator = type;
                root.notification = "";
                lockScreenUi.passwordInputVisible = passwordField;
                lockScreenUi.expectingPrompt = expectingPrompt;
                lockScreenUi.showPrompt = showPrompt;
            }
            onChosenChanged: if (chosen) choose()
            Component.onCompleted: if (chosen) choose()
        }
    }

    MouseArea {
        id: lockScreenRoot
        anchors.fill: parent

        // Shown on a key or click: the pill instead of the hint.
        property bool uiVisible: false
        readonly property bool blockUI: passwordBox.text.length > 0 || Keyboards.KWinVirtualKeyboard.visible

        hoverEnabled: true
        onPressed: { uiVisible = true; passwordBox.forceActiveFocus(); }
        onUiVisibleChanged: {
            if (uiVisible) {
                Window.window.requestActivate();
                fadeoutTimer.restart();
            }
        }

        // macOS: Touch ID works whenever the screen is on, so the lock screen
        // keeps authenticating (the fingerprint alongside the password)
        // while its screen is the active one.
        Timer {
            interval: 1000
            running: !authenticator.unlocked && activeScreenMonitor.active
            repeat: true
            triggeredOnStart: true
            onTriggered: authenticator.startAuthenticating()
        }
        ScreenLocker.ActiveScreenMonitor {
            id: activeScreenMonitor
            lockscreenState: ScreenLocker.LockscreenState
            window: lockScreenRoot.Window.window
            onActiveChanged: {
                if (!active) {
                    lockScreenRoot.uiVisible = false;
                    authenticator.stopAuthenticating();
                }
            }
        }
        Keys.onEscapePressed: {
            // kscreenlocker turns the screen off on Escape.
            if (uiVisible) {
                uiVisible = false;
                if (Keyboards.KWinVirtualKeyboard.visible) Keyboards.KWinVirtualKeyboard.active = false;
                root.clearPassword();
            }
        }
        Keys.onPressed: event => {
            uiVisible = true;
            event.accepted = false;
        }
        // Back to the hint after a while without typing.
        Timer {
            id: fadeoutTimer
            interval: 10000
            onTriggered: if (!lockScreenRoot.blockUI) lockScreenRoot.uiVisible = false
        }

        opacity: 0
        Component.onCompleted: opacity = 1
        Behavior on opacity { NumberAnimation { duration: 450; easing.type: Easing.OutCubic } }

        // ---- The date and the clock ---------------------------------------------------------
        MangoClock {
            id: clock
            visible: config.alwaysShowClock
            anchors.horizontalCenter: parent.horizontalCenter
            y: Math.round(104 * lockScreenUi.unit)
            clockStyle: config.clockStyle
            clockWeight: config.clockWeight
            timeSize: Math.round(225 * lockScreenUi.unit)
        }

        // Now Playing, under the clock, as macOS shows it.
        Loader {
            active: config.showMediaControls
            source: "MediaControls.qml"
            anchors.horizontalCenter: parent.horizontalCenter
            y: clock.y + clock.height + Math.round(30 * lockScreenUi.unit)
            width: Math.round(Math.min(lockScreenUi.width * 0.3, 520 * lockScreenUi.unit * 1.4))
        }

        // ---- Top right: keyboard layout, battery, Wi-Fi, power --------------------------------------
        RowLayout {
            anchors.top: parent.top
            anchors.right: parent.right
            anchors.topMargin: Math.round(8 * lockScreenUi.unit)
            anchors.rightMargin: Math.round(22 * lockScreenUi.unit)
            height: Math.max(26, Math.round(44 * lockScreenUi.unit))
            spacing: Math.round(22 * lockScreenUi.unit)

            PlasmaComponents3.ToolButton {
                id: keyboardButton
                Layout.fillHeight: true
                focusPolicy: Qt.NoFocus
                flat: true
                display: AbstractButton.TextBesideIcon
                icon.name: "input-keyboard-symbolic"
                LayoutMirroring.enabled: true   // the name, then the keyboard
                // macOS: "U.S.", "FR", "DE"...: a two-letter code with dots
                // for the US layout only, as macOS writes it.
                text: {
                    const code = String(keyboardLayoutSwitcher.layoutNames.shortName || "").toUpperCase();
                    return code === "US" ? "U.S." : code;
                }
                font.weight: Font.DemiBold
                Accessible.description: i18ndc("plasma_shell_org.kde.plasma.desktop", "Button to change keyboard layout", "Switch layout")
                onClicked: keyboardLayoutSwitcher.keyboardLayout.switchToNextLayout()
                PW.KeyboardLayoutSwitcher {
                    id: keyboardLayoutSwitcher
                    anchors.fill: parent
                    acceptedButtons: Qt.NoButton
                }
            }
            Battery {}
            // In its own file, so the lock screen works even if the network
            // module ever doesn't load.
            Loader {
                Layout.preferredWidth: Math.max(18, Math.round(30 * lockScreenUi.unit))
                Layout.preferredHeight: Layout.preferredWidth
                source: "MangoWifi.qml"
            }
            // Power: Restart and Shut Down, at once (Plasma's confirmation
            // would open behind the lock screen).
            PlasmaComponents3.ToolButton {
                id: powerButton
                Layout.fillHeight: true
                focusPolicy: Qt.NoFocus
                flat: true
                display: AbstractButton.IconOnly
                icon.name: "system-shutdown-symbolic"
                text: i18ndc("plasma_shell_org.kde.plasma.desktop", "@action:button", "Power")
                visible: sessionManagement.canReboot || sessionManagement.canShutdown
                onClicked: powerMenu.popup(powerButton, 0, powerButton.height)
                PlasmaComponents3.Menu {
                    id: powerMenu
                    PlasmaComponents3.MenuItem {
                        text: i18ndc("plasma_shell_org.kde.plasma.desktop", "@action:button", "Restart")
                        icon.name: "system-reboot-symbolic"
                        enabled: sessionManagement.canReboot
                        onTriggered: sessionManagement.requestReboot(SessionManagement.ConfirmationMode.Skip)
                    }
                    PlasmaComponents3.MenuItem {
                        text: i18ndc("plasma_shell_org.kde.plasma.desktop", "@action:button", "Shut Down")
                        icon.name: "system-shutdown-symbolic"
                        enabled: sessionManagement.canShutdown
                        onTriggered: sessionManagement.requestShutdown(SessionManagement.ConfirmationMode.Skip)
                    }
                }
            }
        }

        // ---- The message ("Show message when locked") ---------------------------------------
        Text {
            visible: config.showLockMessage === true && String(config.lockMessage || "") !== ""
            anchors.horizontalCenter: parent.horizontalCenter
            anchors.bottom: user.top
            anchors.bottomMargin: Math.round(36 * lockScreenUi.unit)
            width: Math.min(implicitWidth, lockScreenUi.width * 0.6)
            horizontalAlignment: Text.AlignHCenter
            wrapMode: Text.Wrap
            text: String(config.lockMessage || "")
            color: Qt.rgba(1, 1, 1, 0.92)
            font.family: "Inter"
            font.pixelSize: Math.max(13, Math.round(24 * lockScreenUi.unit))
            font.weight: Font.DemiBold
        }

        // ---- The person, and the password -----------------------------------------------------
        Column {
            id: user
            anchors.horizontalCenter: parent.horizontalCenter
            y: Math.round(1243 * lockScreenUi.unit)
            spacing: Math.round(14 * lockScreenUi.unit)
            transform: Translate { id: shakeShift }

            SequentialAnimation {
                id: shake
                NumberAnimation { target: shakeShift; property: "x"; to: -18; duration: 55; easing.type: Easing.OutSine }
                NumberAnimation { target: shakeShift; property: "x"; to: 16; duration: 85; easing.type: Easing.InOutSine }
                NumberAnimation { target: shakeShift; property: "x"; to: -11; duration: 80; easing.type: Easing.InOutSine }
                NumberAnimation { target: shakeShift; property: "x"; to: 6; duration: 70; easing.type: Easing.InOutSine }
                NumberAnimation { target: shakeShift; property: "x"; to: 0; duration: 60; easing.type: Easing.OutSine }
            }

            // The picture.
            Item {
                visible: config.showUserNameAndPhoto !== false
                anchors.horizontalCenter: parent.horizontalCenter
                width: Math.max(48, Math.round(74 * lockScreenUi.unit))
                height: width
                // Without a picture: macOS's grey disc with a silhouette.
                Rectangle {
                    id: face
                    anchors.fill: parent
                    radius: width / 2
                    gradient: Gradient {
                        GradientStop { position: 0; color: "#a3a3a8" }
                        GradientStop { position: 1; color: "#7c7c82" }
                    }
                    Kirigami.Icon {
                        visible: photo.status !== Image.Ready
                        anchors.horizontalCenter: parent.horizontalCenter
                        anchors.bottom: parent.bottom
                        width: parent.width * 0.78; height: width
                        source: "user-symbolic"
                        isMask: true
                        color: "white"
                    }
                    Image {
                        id: photo
                        anchors.fill: parent
                        visible: false
                        source: kscreenlocker_userImage !== ""
                                ? "file://" + kscreenlocker_userImage.split("/").map(encodeURIComponent).join("/") : ""
                        sourceSize: Qt.size(width * 2, height * 2)
                        fillMode: Image.PreserveAspectCrop
                    }
                    OpacityMask {
                        visible: photo.status === Image.Ready
                        anchors.fill: parent
                        source: photo
                        maskSource: Rectangle { width: face.width; height: face.height; radius: width / 2 }
                    }
                    layer.enabled: true
                    layer.effect: DropShadow { radius: 14; samples: 29; color: Qt.rgba(0, 0, 0, 0.22); verticalOffset: 2 }
                    TapHandler { onTapped: { lockScreenRoot.uiVisible = true; passwordBox.forceActiveFocus(); } }
                }
                // An account without a password: click to unlock.
                Rectangle {
                    id: noPassword
                    visible: false
                    anchors.fill: parent
                    radius: width / 2
                    color: Qt.rgba(0, 0, 0, 0.25)
                    Kirigami.Icon { anchors.centerIn: parent; width: parent.width * 0.4; height: width; source: "unlock"; color: "white" }
                    TapHandler { onTapped: Qt.quit() }
                }
            }

            // The name.
            Text {
                visible: config.showUserNameAndPhoto !== false
                anchors.horizontalCenter: parent.horizontalCenter
                text: kscreenlocker_userName
                color: "white"
                font.family: "Inter"
                font.pixelSize: Math.max(13, Math.round(25 * lockScreenUi.unit))
                font.weight: Font.Bold
                layer.enabled: true
                layer.effect: DropShadow { radius: 10; samples: 21; color: Qt.rgba(0, 0, 0, 0.25); verticalOffset: 1 }
            }

            // The hint, or the password pill.
            Item {
                anchors.horizontalCenter: parent.horizontalCenter
                width: pill.width
                height: pill.height

                Text {
                    id: hint
                    anchors.centerIn: parent
                    visible: !pill.shown
                    text: lockScreenUi.flash !== "" ? lockScreenUi.flash
                        : capsLockState.locked && lockScreenRoot.uiVisible ? i18ndc("plasma_shell_org.kde.plasma.desktop", "@info:status", "Caps Lock is on")
                        : root.notification !== "" ? root.notification
                        : !lockScreenUi.passwordInputVisible ? i18n("Waiting for authentication…")
                        : lockScreenUi.fingerprint ? i18n("FingerID or Enter Password")
                        : i18n("Enter Password")
                    color: Qt.rgba(1, 1, 1, 0.62)
                    font.family: "Inter"
                    font.pixelSize: Math.max(11, Math.round(20 * lockScreenUi.unit))
                    font.weight: Font.DemiBold
                }

                // macOS 26's password pill: frosted glass, the dots centred,
                // the arrow inside on the right once there's something typed.
                Rectangle {
                    id: pill
                    readonly property bool shown: lockScreenUi.passwordInputVisible
                                                  && (lockScreenRoot.uiVisible || passwordBox.text.length > 0)
                    anchors.centerIn: parent
                    width: Math.max(170, Math.round(300 * lockScreenUi.unit))
                    height: Math.max(26, Math.round(44 * lockScreenUi.unit))
                    radius: height / 2
                    color: Qt.rgba(1, 1, 1, 0.18)
                    border.width: 1
                    border.color: Qt.rgba(1, 1, 1, 0.28)
                    opacity: shown ? 1 : 0
                    visible: opacity > 0
                    Behavior on opacity { NumberAnimation { duration: 160 } }

                    TextInput {
                        id: passwordBox
                        anchors.fill: parent
                        anchors.leftMargin: parent.height * 0.6
                        anchors.rightMargin: parent.height * 1.1
                        verticalAlignment: TextInput.AlignVCenter
                        horizontalAlignment: TextInput.AlignHCenter
                        echoMode: TextInput.Password
                        passwordCharacter: "●"
                        color: "white"
                        selectionColor: Qt.rgba(1, 1, 1, 0.35)
                        font.family: "Inter"
                        font.pixelSize: Math.max(11, Math.round(18 * lockScreenUi.unit))
                        font.letterSpacing: Math.round(2 * lockScreenUi.unit)
                        focus: true
                        // Stays focused even while the pill is hidden: the
                        // first key wakes it, as on macOS.
                        cursorVisible: text.length > 0 && pill.shown
                        cursorDelegate: Rectangle { width: 1.5; color: "white"; visible: passwordBox.cursorVisible }
                        text: PasswordSync.password
                        onAccepted: lockScreenUi.send()
                        Keys.onPressed: event => { lockScreenRoot.uiVisible = true; fadeoutTimer.restart(); event.accepted = false; }
                        Binding {
                            target: PasswordSync
                            property: "password"
                            value: passwordBox.text
                        }
                    }
                    Text {
                        anchors.centerIn: parent
                        visible: passwordBox.text.length === 0
                        text: i18n("Enter Password")
                        color: Qt.rgba(1, 1, 1, 0.55)
                        font.family: "Inter"
                        font.pixelSize: Math.max(11, Math.round(19 * lockScreenUi.unit))
                        font.weight: Font.Medium
                    }
                    // The arrow: a white disc with a dark arrow, inside the pill.
                    AbstractButton {
                        id: goButton
                        anchors.right: parent.right
                        anchors.rightMargin: Math.round(parent.height * 0.14)
                        anchors.verticalCenter: parent.verticalCenter
                        width: parent.height * 0.72
                        height: width
                        opacity: passwordBox.text.length > 0 ? 1 : 0
                        visible: opacity > 0
                        Behavior on opacity { NumberAnimation { duration: 120 } }
                        Accessible.name: i18ndc("plasma_shell_org.kde.plasma.desktop", "@action:button accessible only", "Unlock")
                        focusPolicy: Qt.NoFocus
                        onClicked: lockScreenUi.send()
                        background: Rectangle { radius: width / 2; color: Qt.rgba(1, 1, 1, goButton.down ? 0.6 : 0.85) }
                        contentItem: Kirigami.Icon {
                            source: "go-next-symbolic"
                            color: Qt.rgba(0, 0, 0, 0.75)
                            isMask: true
                            implicitWidth: goButton.width * 0.6
                            implicitHeight: implicitWidth
                        }
                    }
                }
            }

            // Several ways to unlock (password, smart card...): pick one.
            Row {
                anchors.horizontalCenter: parent.horizontalCenter
                visible: authenticators.count > 1
                spacing: Math.round(10 * lockScreenUi.unit)
                Repeater {
                    model: ScreenLocker.AuthenticatorModel
                    delegate: PlasmaComponents3.ToolButton {
                        required property int type
                        required property string iconName
                        required property string tooltip
                        required property bool functional
                        enabled: functional
                        icon.name: iconName
                        checkable: true
                        checked: authenticator.authenticator === type
                        onClicked: authenticator.authenticator = type
                        PlasmaComponents3.ToolTip.text: tooltip
                        PlasmaComponents3.ToolTip.visible: hovered
                    }
                }
            }
        }

        // Volume and brightness while locked.
        Loader {
            z: 2
            active: root.viewVisible
            source: "LockOsd.qml"
            anchors {
                horizontalCenter: parent.horizontalCenter
                bottom: parent.bottom
                bottomMargin: Kirigami.Units.gridUnit
            }
        }
    }
}
