// SPDX-License-Identifier: GPL-3.0-or-later
// Trackpad, as on macOS Tahoe: a two-part switch between Point & Click and
// Scroll & Zoom. Backed by KWin's touchpad settings, which it remembers per
// trackpad. Left out: click pressure, Force Click and Look Up (no pressure
// sensing), and More Gestures (Plasma's gestures are fixed: they can't be
// turned on, off or reassigned).
import QtQuick
import QtQuick.Controls as QQC2
import QtQuick.Layouts
import org.kde.kirigami as Kirigami

SettingsPage {
    id: page
    title: i18n("Trackpad")

    property var pads: []
    function reload() { pads = host.inputDevices().filter(d => d.touchpad); }
    Component.onCompleted: reload()
    readonly property var pad: pads.length ? pads[0] : null
    function set(property, value) {
        pads.forEach(p => host.setInputDevice(p.path, property, value));
        Qt.callLater(reload);
    }
    property int tab: 0     // 0 Point & Click, 1 Scroll & Zoom

    SettingsGroup {
        visible: !page.pad
        Item {
            Layout.fillWidth: true
            implicitHeight: 120
            ColumnLayout {
                anchors.centerIn: parent
                spacing: 8
                Kirigami.Icon { Layout.alignment: Qt.AlignHCenter; implicitWidth: 48; implicitHeight: 48; source: "input-touchpad"; opacity: 0.6 }
                QQC2.Label { Layout.alignment: Qt.AlignHCenter; text: i18n("No trackpad found"); font.weight: Font.DemiBold }
            }
        }
    }

    // ---- The two-part switch ------------------------------------------------------------------------
    Item {
        Layout.fillWidth: true
        Layout.topMargin: 10
        visible: !!page.pad
        implicitHeight: 30
        Rectangle {
            anchors.horizontalCenter: parent.horizontalCenter
            width: Math.min(parent.width, 320); height: parent.height
            radius: 7
            color: Qt.rgba(0.5, 0.5, 0.5, 0.15)
            Row {
                anchors.fill: parent
                anchors.margins: 2
                Repeater {
                    model: [i18n("Point & Click"), i18n("Scroll & Zoom")]
                    delegate: Rectangle {
                        required property string modelData
                        required property int index
                        width: parent.width / 2; height: parent.height
                        radius: 6
                        color: page.tab === index ? (page.dark ? Qt.rgba(1, 1, 1, 0.18) : "white") : "transparent"
                        Behavior on color { ColorAnimation { duration: 150 } }
                        QQC2.Label { anchors.centerIn: parent; text: parent.modelData; font.weight: page.tab === parent.index ? Font.DemiBold : Font.Normal }
                        TapHandler { onTapped: page.tab = parent.index }
                    }
                }
            }
        }
    }

    // ---- Point & Click --------------------------------------------------------------------------------
    SettingsGroup {
        visible: !!page.pad && page.tab === 0
        SettingsRow {
            label: i18n("Tracking speed")
            MacSlider {
                from: -1; to: 1
                value: page.pad ? page.pad.pointerAcceleration : 0
                leftText: i18n("Slow"); rightText: i18n("Fast")
                onMoved: v => page.set("pointerAcceleration", v)
            }
        }
        SettingsRow {
            label: i18n("Secondary click")
            MacComboBox {
                implicitWidth: 260
                // Plasma: click with two fingers ("clickfinger") or in the bottom-right area.
                readonly property var choices: [
                    { name: i18n("Click or Tap with Two Fingers"), clickfinger: true },
                    { name: i18n("Click in Bottom Right Corner"), clickfinger: false },
                ].filter(c => !page.pad || (c.clickfinger ? page.pad.supportsClickMethodClickfinger : page.pad.supportsClickMethodAreas))
                model: choices.map(c => c.name)
                currentIndex: Math.max(0, choices.findIndex(c => c.clickfinger === (!!page.pad && page.pad.clickMethodClickfinger)))
                onActivated: {
                    const finger = choices[currentIndex].clickfinger;
                    page.set("clickMethodClickfinger", finger);
                    page.set("clickMethodAreas", !finger);
                    // Two-finger tap is the right button, as on macOS.
                    page.set("lmrTapButtonMap", false);
                }
            }
        }
        SettingsRow {
            label: i18n("Tap to click")
            description: i18n("Tap with one finger")
            MacSwitch {
                checked: !!page.pad && page.pad.tapToClick
                onToggled: page.set("tapToClick", checked)
            }
        }
        SettingsRow {
            label: i18n("Tap to drag")
            description: i18n("Tap twice and keep your finger down to drag")
            MacSwitch {
                enabled: !!page.pad && page.pad.tapToClick
                checked: !!page.pad && page.pad.tapAndDrag
                onToggled: page.set("tapAndDrag", checked)
            }
        }
        SettingsRow {
            label: i18n("Drag lock")
            description: i18n("Lifting your finger briefly doesn't end a drag")
            MacSwitch {
                enabled: !!page.pad && page.pad.tapToClick && page.pad.tapAndDrag
                checked: !!page.pad && page.pad.tapDragLock
                onToggled: page.set("tapDragLock", checked)
            }
        }
        SettingsRow {
            visible: !!page.pad && page.pad.supportsDisableWhileTyping
            label: i18n("Ignore trackpad while typing")
            MacSwitch {
                checked: !!page.pad && page.pad.disableWhileTyping
                onToggled: page.set("disableWhileTyping", checked)
            }
        }
        SettingsRow {
            visible: !!page.pad && page.pad.supportsDisableEventsOnExternalMouse
            label: i18n("Ignore trackpad when a mouse is connected")
            separator: false
            MacSwitch {
                checked: !!page.pad && page.pad.disableEventsOnExternalMouse
                onToggled: page.set("disableEventsOnExternalMouse", checked)
            }
        }
    }

    // ---- Scroll & Zoom -----------------------------------------------------------------------------------
    SettingsGroup {
        visible: !!page.pad && page.tab === 1
        SettingsRow {
            label: i18n("Natural scrolling")
            description: i18n("Content tracks finger movement")
            MacSwitch {
                checked: !!page.pad && page.pad.naturalScroll
                onToggled: page.set("naturalScroll", checked)
            }
        }
        SettingsRow {
            label: i18n("Scrolling speed")
            MacSlider {
                from: 0.2; to: 3
                value: page.pad ? page.pad.scrollFactor : 1
                leftText: i18n("Slow"); rightText: i18n("Fast")
                onMoved: v => page.set("scrollFactor", Math.round(v * 20) / 20)
            }
        }
        SettingsRow {
            label: i18n("Scroll with")
            separator: false
            MacComboBox {
                implicitWidth: 200
                readonly property var choices: [
                    { name: i18n("Two Fingers"), twoFinger: true },
                    { name: i18n("Right Edge"), twoFinger: false },
                ].filter(c => !page.pad || (c.twoFinger ? page.pad.supportsScrollTwoFinger : page.pad.supportsScrollEdge))
                model: choices.map(c => c.name)
                currentIndex: Math.max(0, choices.findIndex(c => c.twoFinger === (!!page.pad && page.pad.scrollTwoFinger)))
                onActivated: {
                    const two = choices[currentIndex].twoFinger;
                    page.set("scrollTwoFinger", two);
                    page.set("scrollEdge", !two);
                }
            }
        }
    }
    QQC2.Label {
        visible: !!page.pad && page.tab === 1
        Layout.fillWidth: true
        Layout.leftMargin: 4
        wrapMode: Text.Wrap
        opacity: 0.55
        font.pointSize: Kirigami.Theme.smallFont.pointSize
        text: i18n("Pinch with two fingers to zoom in apps that support it.")
    }
}
