// SPDX-License-Identifier: GPL-2.0-or-later
// MangoOS: macOS 27's password field, the same on the lock screen
// (LockScreenUi.qml) and the login screen (build/login-greeter.py), so the
// two can't drift apart. Measured from macOS 27 "Golden Gate" (in
// 1500-tall units): 251 x 51, frosted glass, "Enter Password" from the
// left after the cursor, the arrow inside once something is typed, and a
// "?" 34 across, 16 to the right.
// Split out of LockScreenUi.qml (based on Plasma's), 2026-12-27.
import QtQuick
import QtQuick.Controls
import Qt5Compat.GraphicalEffects
import org.kde.kirigami as Kirigami
import org.kde.ki18n

// macOS 27's password field: frosted glass (the wallpaper behind
// it blurred, as About This Mac's glass: KWin's blur at strength
// 15, ~24 units here), a fifth white over it, a lit rim; the
// placeholder and the dots from the left, after the cursor; the
// arrow inside on the right once there's something typed.
Item {
    id: field
    // Scales off the screen's height (1500 units), as the lock screen does.
    property real unit: 1
    // The wallpaper item to blur behind the field (null: no blur, a tint).
    property Item wallpaper: null
    // Change to re-work out what's behind the field once it has moved.
    property var moved
    readonly property alias input: passwordBox
    signal send()
    signal help()
    signal typed()

    width: pill.width
    height: pill.height

    Item {
        id: pill
        width: Math.max(140, Math.round(251 * field.unit))
        height: Math.max(30, Math.round(51 * field.unit))

        // The blurred wallpaper behind the field.
        Item {
            id: glass
            anchors.fill: parent
            visible: field.wallpaper !== null
            readonly property real blurRadius: Math.max(10, Math.round(24 * field.unit))
            layer.enabled: true
            layer.effect: OpacityMask {
                maskSource: Rectangle { width: glass.width; height: glass.height; radius: height / 2 }
            }
            ShaderEffectSource {
                id: behind
                readonly property real pad: glass.blurRadius * 2
                x: -pad; y: -pad
                width: glass.width + pad * 2
                height: glass.height + pad * 2
                visible: false
                live: true
                sourceItem: field.wallpaper
                sourceRect: {
                    // (Re-worked out when the field moves.)
                    void [field.moved];
                    if (!field.wallpaper) return Qt.rect(0, 0, 0, 0);
                    const p = glass.mapToItem(field.wallpaper, -pad, -pad);
                    return Qt.rect(p.x, p.y, width, height);
                }
            }
            GaussianBlur {
                anchors.fill: behind
                source: behind
                radius: glass.blurRadius
                samples: glass.blurRadius * 2 + 1
            }
        }
        Rectangle {
            anchors.fill: parent
            radius: height / 2
            color: Qt.rgba(1, 1, 1, glass.visible ? 0.2 : 0.24)
        }
        // The rim: lit at the top and the ends, as macOS's glass.
        Rectangle {
            anchors.fill: parent
            radius: height / 2
            color: "transparent"
            border.width: Math.max(1, Math.round(1.6 * field.unit))
            border.color: Qt.rgba(1, 1, 1, 0.22)
        }
        Rectangle {
            anchors.fill: parent
            radius: height / 2
            color: "transparent"
            border.width: Math.max(1, Math.round(1.6 * field.unit))
            border.color: Qt.rgba(1, 1, 1, 0.3)
            layer.enabled: true
            layer.effect: OpacityMask {
                maskSource: LinearGradient {
                    width: pill.width; height: pill.height
                    start: Qt.point(0, 0); end: Qt.point(0, pill.height)
                    gradient: Gradient {
                        GradientStop { position: 0; color: "white" }
                        GradientStop { position: 0.35; color: "transparent" }
                    }
                }
            }
        }

        TextInput {
            id: passwordBox
            anchors.fill: parent
            anchors.leftMargin: Math.round(19 * field.unit)
            anchors.rightMargin: parent.height * 1.0
            verticalAlignment: TextInput.AlignVCenter
            horizontalAlignment: TextInput.AlignLeft
            echoMode: TextInput.Password
            passwordCharacter: "●"
            color: "white"
            selectionColor: Qt.rgba(1, 1, 1, 0.35)
            font.family: "Inter"
            font.pixelSize: Math.max(11, Math.round(19 * field.unit))
            font.letterSpacing: Math.round(2 * field.unit)
            clip: true
            // Always focused, so typing goes straight in, as on
            // macOS; the cursor blinks at the start.
            focus: true
            cursorVisible: true
            cursorDelegate: Rectangle {
                width: Math.max(1.5, 2.4 * field.unit)
                color: "white"
                visible: passwordBox.cursorVisible && blink.on
            }
            Timer {
                id: blink
                property bool on: true
                interval: 530; running: true; repeat: true
                onTriggered: on = !on
            }
            onTextChanged: blink.on = true
                onAccepted: field.send()
            Keys.onPressed: event => { field.typed(); event.accepted = false; }
        }
        Text {
            x: passwordBox.x + Math.round(3 * field.unit)
            anchors.verticalCenter: parent.verticalCenter
            // Fits inside the field, in any language.
            width: pill.width - x - Math.round(16 * field.unit)
            fontSizeMode: Text.HorizontalFit
            minimumPixelSize: 9
            visible: passwordBox.text.length === 0
            text: i18n("Enter Password")
            color: Qt.rgba(1, 1, 1, 0.5)
            font.family: "Inter"
            font.pixelSize: Math.max(11, Math.round(19.5 * field.unit))
            font.weight: Font.Medium
        }
        // The arrow: a white disc with a dark arrow, inside the field.
        AbstractButton {
            id: goButton
            anchors.right: parent.right
            anchors.rightMargin: Math.round(parent.height * 0.14)
            anchors.verticalCenter: parent.verticalCenter
            width: parent.height * 0.68
            height: width
            opacity: passwordBox.text.length > 0 ? 1 : 0
            visible: opacity > 0
            Behavior on opacity { NumberAnimation { duration: 120 } }
            Accessible.name: i18ndc("plasma_shell_org.kde.plasma.desktop", "@action:button accessible only", "Unlock")
            focusPolicy: Qt.NoFocus
            onClicked: field.send()
            background: Rectangle { radius: width / 2; color: Qt.rgba(1, 1, 1, goButton.down ? 0.6 : 0.85) }
            contentItem: Kirigami.Icon {
                source: "go-next-symbolic"
                color: Qt.rgba(0, 0, 0, 0.75)
                isMask: true
                implicitWidth: goButton.width * 0.6
                implicitHeight: implicitWidth
            }
        }
        TapHandler { onTapped: passwordBox.forceActiveFocus() }
    }

    // The "?": a thin ring with a question mark, beside the field.
    AbstractButton {
        id: helpButton
        anchors.left: pill.right
        anchors.leftMargin: Math.round(16 * field.unit)
        anchors.verticalCenter: pill.verticalCenter
        width: Math.max(20, Math.round(34 * field.unit))
        height: width
        focusPolicy: Qt.NoFocus
        Accessible.name: i18n("Forgot your password?")
        onClicked: field.help()
        background: Rectangle {
            radius: width / 2
            color: helpButton.down ? Qt.rgba(1, 1, 1, 0.18) : "transparent"
            border.width: Math.max(1, Math.round(2 * field.unit))
            border.color: Qt.rgba(1, 1, 1, 0.66)
        }
        contentItem: Text {
            text: "?"
            horizontalAlignment: Text.AlignHCenter
            verticalAlignment: Text.AlignVCenter
            color: Qt.rgba(1, 1, 1, 0.66)
            font.family: "Inter"
            font.pixelSize: Math.round(helpButton.height * 0.6)
            font.weight: Font.DemiBold
        }
    }
}
