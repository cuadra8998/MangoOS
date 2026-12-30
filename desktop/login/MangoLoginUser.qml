// SPDX-License-Identifier: GPL-3.0-or-later
// MangoOS login screen (after a cold boot): the picture, the name and the
// password field, laid out exactly as on the lock screen (desktop/lockscreen/
// LockScreenUi.qml, measured from macOS 27 "Golden Gate"), with the same
// field (MangoPasswordField.qml). Under the field: "Your password is
// required to log in", as macOS says after a restart (the lock screen says
// "FingerID or Enter Password" there).
//
// Plasma Login's own picture, name and field stay underneath, unseen: what
// is typed here goes into its field, and Enter logs in through it, so the
// login itself is Plasma Login's (build/login-greeter.py puts this on screen).
import QtQuick
import QtQuick.Window
import Qt5Compat.GraphicalEffects
import org.kde.kirigami as Kirigami
import org.kde.ki18n
import org.kde.plasma.private.keyboardindicator as KeyboardIndicator

Item {
    id: login
    // Plasma Login's screen (Breeze's SessionManagementScreen) and its field.
    property Item screen: null
    property Item breezeField: null
    readonly property real unit: height / 1500
    readonly property Item user: screen ? screen.userListCurrentItem : null
    property bool sent: false

    // The login screen's wallpaper (mangoos-login-wallpaper keeps it here),
    // drawn as the wallpaper is, for the field to blur. (Plasma Login draws
    // the wallpaper itself outside this window.)
    Image {
        id: wallpaperCopy
        readonly property var kinds: ["png", "jpg", "webp", "jxl", "avif"]
        property int kind: 0
        anchors.fill: parent
        // Not drawn (it would cover the clock); the field reads it.
        visible: false
        fillMode: Image.PreserveAspectCrop
        asynchronous: true
        cache: false
        sourceSize: Qt.size(login.width, login.height)
        source: kind < kinds.length ? "file:///var/lib/mangoos-login/wallpaper." + kinds[kind] : ""
        onStatusChanged: if (status === Image.Error) kind++
    }

    Column {
        id: block
        anchors.horizontalCenter: parent.horizontalCenter
        y: Math.round(1187 * login.unit)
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

        // The picture (macOS's grey disc with a silhouette without one).
        Rectangle {
            id: face
            anchors.horizontalCenter: parent.horizontalCenter
            width: Math.max(44, Math.round(73 * login.unit))
            height: width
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
                source: login.user && login.user.avatarPath ? login.user.avatarPath : ""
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

        Item { width: 1; height: Math.round(25 * login.unit) }

        // The name.
        Text {
            anchors.horizontalCenter: parent.horizontalCenter
            text: login.user ? (login.user.name || login.user.userName || "") : ""
            color: "white"
            font.family: "Inter Display"
            font.pixelSize: Math.max(13, Math.round(25 * login.unit))
            font.weight: Font.Bold
            layer.enabled: true
            layer.effect: DropShadow { radius: 10; samples: 21; color: Qt.rgba(0, 0, 0, 0.25); verticalOffset: 1 }
        }

        Item { width: 1; height: Math.round(19 * login.unit) }

        MangoPasswordField {
            id: field
            anchors.horizontalCenter: parent.horizontalCenter
            unit: login.unit
            wallpaper: wallpaperCopy.status === Image.Ready ? wallpaperCopy : null
            moved: [block.y, shakeShift.x, login.width, login.height]
            onSend: login.send()
            onHelp: {
                login.flash = i18n("If you forgot your password, you can reset it in MangoOS Recovery.");
                flashTimer.restart();
            }
            Component.onCompleted: input.forceActiveFocus()
        }

        Item { width: 1; height: Math.round(12 * login.unit) }

        // Under the field: macOS's line after a restart, or a message.
        Text {
            anchors.horizontalCenter: parent.horizontalCenter
            width: Math.round(275 * login.unit)
            horizontalAlignment: Text.AlignHCenter
            wrapMode: Text.WordWrap
            text: login.flash !== "" ? login.flash
                : capsLock.locked ? i18nd("plasma_login", "Caps Lock is on")
                : login.message !== "" ? login.message
                : i18n("Your password is required to log in")
            color: Qt.rgba(1, 1, 1, 0.9)
            font.family: "Inter"
            font.pixelSize: Math.max(11, Math.round(19 * login.unit))
            font.weight: Font.DemiBold
            lineHeight: 0.92
            layer.enabled: true
            layer.effect: DropShadow { radius: 8; samples: 17; color: Qt.rgba(0, 0, 0, 0.3); verticalOffset: 1 }
        }
    }

    property string flash: ""
    // Plasma Login's message (a security key's "touch it", say), without
    // "Login Failed": a wrong password only shakes the field, as on macOS.
    readonly property string message: {
        const failed = i18nd("plasma_login", "Login Failed");
        const text = login.screen && login.screen.notificationMessage ? String(login.screen.notificationMessage) : "";
        return text.split(" • ").filter(part => part !== failed && part !== "Login Failed").join(" • ");
    }
    Timer { id: flashTimer; interval: 6000; onTriggered: login.flash = "" }
    KeyboardIndicator.KeyState { id: capsLock; key: Qt.Key_CapsLock }

    // Typing goes here, always (Plasma Login may take the focus back).
    Connections {
        target: field.input
        function onActiveFocusChanged() {
            if (!field.input.activeFocus) Qt.callLater(() => field.input.forceActiveFocus());
        }
        function onTextChanged() { if (login.breezeField) login.breezeField.text = field.input.text; }
    }
    // Logging in, through Plasma Login's own field.
    function send() {
        if (!breezeField || field.input.text.length === 0) return;
        breezeField.text = field.input.text;
        sent = true;
        breezeField.accepted();
    }
    // A wrong password: Plasma Login empties its field; macOS shakes and
    // empties, with no message.
    Connections {
        target: login.breezeField
        function onTextChanged() {
            if (login.sent && login.breezeField.text.length === 0 && field.input.text.length > 0) {
                login.sent = false;
                field.input.text = "";
                shake.restart();
            }
        }
    }
}
