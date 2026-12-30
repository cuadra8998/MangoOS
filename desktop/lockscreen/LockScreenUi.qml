/*
    MangoOS lock screen: macOS 26's, built on Plasma's lock screen (which
    keeps doing the unlocking: kscreenlocker's authenticator, PAM).

    As on macOS 26 and 27 "Golden Gate" (measured at 2306 x 1500; the
    picture, name and password field re-measured from macOS 27's, 2026-12-27):
      - the wallpaper, clear (no blur, no dimming);
      - the date (~3.6% of the height) and the Liquid Glass clock (digits
        ~10% tall) centred near the top, the clock's middle at ~19%;
      - top right: the keyboard layout, the battery and Wi-Fi (MangoStatus.qml);
      - low in the middle: the picture (72 across, centred at 1223), the
        name in bold under it, and the password field (251 x 51), always
        there and ready to type in: frosted glass (the wallpaper behind it
        blurred, as About This Mac's glass), "Enter Password" in it, a "?" beside it, and an arrow once
        there's something to send; a wrong password shakes it and empties
        it, with no message, as on macOS;
      - under the field: "FingerID or Enter Password" (the login screen,
        after a cold boot, says "Your password is required to log in"
        there instead); messages (Caps Lock, a fingerprint that doesn't
        match) show there for a moment;
      - a finger on the reader shows a small fingerprint at the top middle
        (MangoFingerprint.qml): its ridges light up, white when it unlocks,
        red with a shake when it doesn't match.
    FingerID works whenever the lock screen is up, with no click or key
    needed: the fingerprint is tried alongside the password
    (kde-fingerprint), and can be turned off in System Settings > FingerID
    & Password.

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
import QtCore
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
    // A password was sent (so a success is the password's, not the finger's).
    property bool passwordSent: false
    // The fingerprint reader rests after an overheating or a waking error.
    property bool fingerprintResting: false
    // The field's text box (MangoPasswordField.qml).
    readonly property TextInput passwordBox: field.input
    // The password, kept in step across screens (Plasma's PasswordSync).
    Binding {
        target: PasswordSync
        property: "password"
        value: lockScreenUi.passwordBox ? lockScreenUi.passwordBox.text : ""
    }
    Component.onCompleted: passwordBox.text = Qt.binding(() => PasswordSync.password)

    // Scales off the screen's height, as macOS's lock screen does.
    readonly property real unit: height / 1500

    // FingerID: the fingerprint login rule is on every MangoOS, so
    // kscreenlocker always offers it; it's only used when this computer has
    // a reader with one of this person's fingers saved (a marker made at
    // login, mangoos-fingerid-env.sh; a picture, as that's what this can
    // load). Otherwise "Enter Password" alone and no fingerprint (2026-12-30).
    readonly property bool fingerprint: (authenticator.authenticatorTypes & ScreenLocker.Authenticator.Fingerprint) !== 0
        && fingerReady.status === Image.Ready
    Image {
        id: fingerReady
        visible: false
        asynchronous: false
        cache: false
        source: StandardPaths.writableLocation(StandardPaths.RuntimeLocation) + "/mangoos-fingerid-ready.svg"
    }
    // The wallpaper (kscreenlocker puts it beside this, under it), which
    // the password field blurs.
    readonly property Item wallpaper: {
        const kids = lockScreenUi.parent ? lockScreenUi.parent.children : [];
        for (let i = 0; i < kids.length; i++)
            if (String(kids[i]).startsWith("WallpaperItem")) return kids[i];
        return null;
    }
    // A message to show under the field for a moment (caps lock is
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
            if (kind != 0) { // the fingerprint gave up
                // (The reader's own trouble isn't a finger that didn't match.)
                if (Date.now() - lockScreenUi.readerTroubleAt < 2000) return;
                fingerGlyph.fail();
                lockScreenUi.flash = i18n("Try Again");
                flashTimer.restart();
                shake.restart();
                return;
            }
            // macOS: no message; the pill shakes and empties.
            lockScreenUi.passwordSent = false;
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
            // The finger: the glyph lights up white first, then it unlocks.
            if (!lockScreenUi.passwordSent && passwordBox.text.length === 0) {
                fingerGlyph.succeed();
                quitTimer.start();
                return;
            }
            Qt.quit();
        }
        function onInfoMessageChanged() { if (lockScreenUi.showPrompt) lockScreenUi.handleMessage(authenticator.infoMessage); }
        function onErrorMessageChanged() { lockScreenUi.handleMessage(authenticator.errorMessage); }
        function onPromptForSecretChanged() { passwordBox.forceActiveFocus(); }
        // pam_fprintd's notes: a finger that wasn't read well ("Swipe was
        // too short", "not centred") means a finger was there: the glyph
        // shows it. The reader's own troubles (too hot, just woken) aren't
        // shown; it rests and tries again by itself.
        function onNoninteractiveInfo(kind, which) {
            if (kind & ScreenLocker.Authenticator.Fingerprint)
                lockScreenUi.fingerNote(which.infoMessage);
        }
        function onNoninteractiveError(kind, which) {
            if (kind & ScreenLocker.Authenticator.Fingerprint)
                lockScreenUi.fingerNote(which.errorMessage);
        }
        function onInPasswordDelayChanged() {
            if (!authenticator.inPasswordDelay && lockScreenUi.pendingPassword.length > 0) {
                authenticator.respond(lockScreenUi.pendingPassword);
                lockScreenUi.pendingPassword = "";
                passwordBox.enabled = true;
            }
        }
    }
    property double readerTroubleAt: 0
    function fingerNote(msg) {
        msg = String(msg || "");
        if (/overheat|suspend|busy|disconnect|claim|error/i.test(msg)) {
            lockScreenUi.readerTroubleAt = Date.now();
            // 60 s after overheating (libfprint cools it down), 3 s otherwise.
            restTimer.interval = /overheat/i.test(msg) ? 60000 : 3000;
            lockScreenUi.fingerprintResting = true;
            restTimer.restart();
        } else if (/match/i.test(msg)) {
            // A finger that isn't one of yours: red, a shake, "Try Again".
            fingerGlyph.fail();
            lockScreenUi.flash = i18n("Try Again");
            flashTimer.restart();
            shake.restart();
        } else if (/swipe|centr|center|again|short|fast|remove/i.test(msg)) {
            fingerGlyph.touch();
        }
    }
    Timer { id: restTimer; onTriggered: lockScreenUi.fingerprintResting = false }
    Timer { id: quitTimer; interval: 520; onTriggered: Qt.quit() }
    Timer { id: flashTimer; interval: 2200; onTriggered: { lockScreenUi.flash = ""; interval = 2200; } }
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
        lockScreenUi.passwordSent = true;
        if (authenticator.inPasswordDelay) {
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

        // macOS: Touch ID works whenever the lock screen is up, without a
        // click or a key first, so the lock screen keeps authenticating (the
        // fingerprint alongside the password) on every screen, active or
        // not. kscreenlocker doesn't restart the fingerprint after a try, so
        // this does; every 2.5 s, since three failures within 2 s of each
        // other (the reader just woken from sleep) would turn it off for
        // the rest of the lock.
        Timer {
            interval: 2500
            running: !authenticator.unlocked && !lockScreenUi.fingerprintResting && !quitTimer.running
            // (Without FingerID, once: the password needs no retrying.)
            repeat: lockScreenUi.fingerprint
            triggeredOnStart: true
            onTriggered: authenticator.startAuthenticating()
        }
        ScreenLocker.ActiveScreenMonitor {
            id: activeScreenMonitor
            lockscreenState: ScreenLocker.LockscreenState
            window: lockScreenRoot.Window.window
            onActiveChanged: if (!active) lockScreenRoot.uiVisible = false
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
            y: Math.round(135 * lockScreenUi.unit)
            clockStyle: config.clockStyle
            clockWeight: config.clockWeight
            timeSize: Math.round(213 * lockScreenUi.unit)
        }

        // Now Playing, under the clock, as macOS shows it.
        Loader {
            active: config.showMediaControls
            source: "MediaControls.qml"
            anchors.horizontalCenter: parent.horizontalCenter
            y: clock.y + clock.height + Math.round(30 * lockScreenUi.unit)
            width: Math.round(Math.min(lockScreenUi.width * 0.3, 520 * lockScreenUi.unit * 1.4))
        }

        // ---- Top right: keyboard layout, battery, Wi-Fi (no power button, as on macOS) --------------
        MangoStatus {
            anchors.top: parent.top
            anchors.right: parent.right
            anchors.topMargin: Math.round(8 * lockScreenUi.unit)
            anchors.rightMargin: Math.round(30 * lockScreenUi.unit)
            height: Math.max(26, Math.round(44 * lockScreenUi.unit))
            unit: lockScreenUi.unit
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

        // ---- The finger on the reader: a small fingerprint at the top middle ------------------
        MangoFingerprint {
            id: fingerGlyph
            visible: lockScreenUi.fingerprint
            anchors.horizontalCenter: parent.horizontalCenter
            y: Math.round(14 * lockScreenUi.unit)
            size: Math.max(26, Math.round(46 * lockScreenUi.unit))
        }

        // ---- The person, and the password -----------------------------------------------------
        // macOS 27 (in 1500-tall units): the picture 72 across, centred at
        // 1223; the name's capitals from 1291; the field 251 x 51, centred
        // at 1361; the "?" 34 across, 16 to the right of the field;
        // messages from 1398.
        Column {
            id: user
            anchors.horizontalCenter: parent.horizontalCenter
            y: Math.round(1187 * lockScreenUi.unit)
            spacing: 0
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
                id: pictureBox
                visible: config.showUserNameAndPhoto !== false
                anchors.horizontalCenter: parent.horizontalCenter
                width: Math.max(44, Math.round(73 * lockScreenUi.unit))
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

            Item { width: 1; height: Math.round(25 * lockScreenUi.unit); visible: pictureBox.visible }

            // The name.
            Text {
                visible: config.showUserNameAndPhoto !== false
                anchors.horizontalCenter: parent.horizontalCenter
                text: kscreenlocker_userName
                color: "white"
                font.family: "Inter Display"
                font.pixelSize: Math.max(13, Math.round(25 * lockScreenUi.unit))
                font.weight: Font.Bold
                layer.enabled: true
                layer.effect: DropShadow { radius: 10; samples: 21; color: Qt.rgba(0, 0, 0, 0.25); verticalOffset: 1 }
            }

            Item { width: 1; height: Math.round(19 * lockScreenUi.unit) }

            // macOS 27's password field (MangoPasswordField.qml, shared with
            // the login screen).
            MangoPasswordField {
                id: field
                anchors.horizontalCenter: parent.horizontalCenter
                visible: lockScreenUi.passwordInputVisible
                unit: lockScreenUi.unit
                wallpaper: lockScreenUi.wallpaper
                moved: [user.y, shakeShift.x, lockScreenUi.width, lockScreenUi.height]
                onSend: lockScreenUi.send()
                onTyped: { lockScreenRoot.uiVisible = true; fadeoutTimer.restart(); }
                onHelp: {
                    lockScreenUi.flash = i18n("If you forgot your password, you can reset it in MangoOS Recovery.");
                    flashTimer.interval = 6000;
                    flashTimer.restart();
                }
            }

            Item { width: 1; height: Math.round(12 * lockScreenUi.unit) }

            // Messages, under the field: Caps Lock, a finger that didn't
            // match, a note from PAM, the "?".
            Text {
                id: hint
                anchors.horizontalCenter: parent.horizontalCenter
                width: Math.round(275 * lockScreenUi.unit)
                horizontalAlignment: Text.AlignHCenter
                wrapMode: Text.WordWrap
                text: lockScreenUi.flash !== "" ? lockScreenUi.flash
                    : capsLockState.locked ? i18ndc("plasma_shell_org.kde.plasma.desktop", "@info:status", "Caps Lock is on")
                    : root.notification !== "" ? root.notification
                    : !lockScreenUi.passwordInputVisible ? i18n("Waiting for authentication…")
                    // macOS: "Your password is required to log in" only after
                    // a cold boot (the login screen); once logged in (sleep,
                    // locking), the finger works too.
                    : lockScreenUi.fingerprint ? i18n("FingerID or Enter Password")
                    : ""
                color: Qt.rgba(1, 1, 1, 0.9)
                font.family: "Inter"
                font.pixelSize: Math.max(11, Math.round(19 * lockScreenUi.unit))
                font.weight: Font.DemiBold
                lineHeight: 0.92
                layer.enabled: true
                layer.effect: DropShadow { radius: 8; samples: 17; color: Qt.rgba(0, 0, 0, 0.3); verticalOffset: 1 }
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
