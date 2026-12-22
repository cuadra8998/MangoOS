// SPDX-License-Identifier: GPL-3.0-or-later
// Trackpad, as on macOS 26 Tahoe: the trackpad and a small desktop showing the
// gesture under the pointer, then a three-part switch between Point & Click,
// Scroll & Zoom and More Gestures. Backed by KWin's touchpad settings, which
// it remembers per trackpad, and by MangoOS Gestures (kwinrc,
// [Effect-mangoos_gestures]; the two-finger edge swipe is mangoos-edge-swipe).
// Left out, as this hardware can't: click pressure, Quiet Click, Force Click
// and Look Up, and zoom, smart zoom and rotate (apps take pinches themselves).
import QtQuick
import QtQuick.Controls as QQC2
import QtQuick.Layouts
import org.kde.kirigami as Kirigami

SettingsPage {
    id: page
    title: i18n("Trackpad")

    property var pads: []
    function reload() { pads = host.inputDevices().filter(d => d.touchpad); }
    Component.onCompleted: { reload(); readGestures(); }
    readonly property var pad: pads.length ? pads[0] : null
    function set(property, value) {
        pads.forEach(p => host.setInputDevice(p.path, property, value));
        Qt.callLater(reload);
    }
    property int tab: 0     // 0 Point & Click, 1 Scroll & Zoom, 2 More Gestures

    // The picture shows the row under the pointer, else the tab's first.
    property string hoveredGesture: ""
    function hover(on, gesture) {
        if (on) hoveredGesture = gesture;
        else if (hoveredGesture === gesture) hoveredGesture = "";
    }
    readonly property string gesture: hoveredGesture || ["point", "natural", "nc"][tab]

    // ---- MangoOS Gestures ----
    property var gestures: ({})
    function readGestures() {
        const g = "Effect-mangoos_gestures";
        gestures = {
            NotificationCenter: host.readConfig("kwinrc", g, "NotificationCenter", "true") !== "false",
            MissionControl: Number(host.readConfig("kwinrc", g, "MissionControl", "3")),
            AppExpose: Number(host.readConfig("kwinrc", g, "AppExpose", "0")),
            Launchpad: host.readConfig("kwinrc", g, "Launchpad", "true") !== "false",
            ShowDesktop: host.readConfig("kwinrc", g, "ShowDesktop", "true") !== "false",
        };
    }
    function setGesture(key, value) {
        host.writeConfig("kwinrc", "Effect-mangoos_gestures", key, String(value));
        host.kwinReconfigure();
        readGestures();
    }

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

    TrackpadPreview {
        visible: !!page.pad
        gesture: page.gesture
    }

    // ---- The three-part switch: a 24-point capsule, the chosen part in the
    // accent colour, 16 below the pictures and 22 above the settings. ----
    Item {
        Layout.fillWidth: true
        Layout.topMargin: 10
        Layout.bottomMargin: 16
        visible: !!page.pad
        implicitHeight: 24
        Rectangle {
            id: track
            anchors.horizontalCenter: parent.horizontalCenter
            width: parts.width; height: parent.height
            radius: height / 2
            color: page.dark ? Qt.rgba(1, 1, 1, 0.1) : Qt.rgba(0, 0, 0, 0.07)
            Row {
                id: parts
                Repeater {
                    model: [i18n("Point & Click"), i18n("Scroll & Zoom"), i18n("More Gestures")]
                    delegate: Item {
                        id: part
                        required property string modelData
                        required property int index
                        readonly property bool chosen: page.tab === index
                        width: label.implicitWidth + 36; height: track.height
                        Rectangle {
                            anchors.fill: parent
                            radius: height / 2
                            color: Kirigami.Theme.highlightColor
                            opacity: part.chosen ? 1 : 0
                            Behavior on opacity { NumberAnimation { duration: 150 } }
                        }
                        // a hairline between two parts that aren't chosen
                        Rectangle {
                            visible: part.index > 0 && !part.chosen && page.tab !== part.index - 1
                            width: 1; height: 12
                            anchors.verticalCenter: parent.verticalCenter
                            color: Qt.rgba(0.5, 0.5, 0.5, 0.35)
                        }
                        QQC2.Label {
                            id: label
                            anchors.centerIn: parent
                            text: part.modelData
                            color: part.chosen ? Kirigami.Theme.highlightedTextColor : Kirigami.Theme.textColor
                        }
                        TapHandler { onTapped: page.tab = part.index }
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
            highlightOnHover: true
            onHoveredChanged: page.hover(hovered, "point")
            MacSlider {
                from: -1; to: 1
                value: page.pad ? page.pad.pointerAcceleration : 0
                leftText: i18n("Slow"); rightText: i18n("Fast")
                onMoved: v => page.set("pointerAcceleration", v)
            }
        }
        SettingsRow {
            label: i18n("Secondary click")
            highlightOnHover: true
            onHoveredChanged: page.hover(hovered, "secondary")
            MacComboBox {
                // Plasma: click with two fingers ("clickfinger") or in the bottom-right area.
                readonly property var choices: [
                    { name: i18n("Click with Two Fingers"), clickfinger: true },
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
            highlightOnHover: true
            onHoveredChanged: page.hover(hovered, "tap")
            separator: false
            MacSwitch {
                checked: !!page.pad && page.pad.tapToClick
                onToggled: page.set("tapToClick", checked)
            }
        }
    }
    // What macOS keeps in Accessibility > Pointer Control, and Plasma's own.
    SettingsGroup {
        visible: !!page.pad && page.tab === 0
        SettingsRow {
            label: i18n("Tap to drag")
            description: i18n("Tap twice and keep your finger down to drag")
            highlightOnHover: true
            onHoveredChanged: page.hover(hovered, "drag")
            MacSwitch {
                enabled: !!page.pad && page.pad.tapToClick
                checked: !!page.pad && page.pad.tapAndDrag
                onToggled: page.set("tapAndDrag", checked)
            }
        }
        SettingsRow {
            label: i18n("Drag lock")
            description: i18n("Lifting your finger briefly doesn't end a drag")
            highlightOnHover: true
            onHoveredChanged: page.hover(hovered, "drag")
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
            highlightOnHover: true
            onHoveredChanged: page.hover(hovered, "natural")
            MacSwitch {
                checked: !!page.pad && page.pad.naturalScroll
                onToggled: page.set("naturalScroll", checked)
            }
        }
        SettingsRow {
            label: i18n("Scrolling speed")
            highlightOnHover: true
            onHoveredChanged: page.hover(hovered, "speed")
            MacSlider {
                from: 0.2; to: 3
                value: page.pad ? page.pad.scrollFactor : 1
                leftText: i18n("Slow"); rightText: i18n("Fast")
                onMoved: v => page.set("scrollFactor", Math.round(v * 20) / 20)
            }
        }
        SettingsRow {
            label: i18n("Scroll with")
            highlightOnHover: true
            onHoveredChanged: page.hover(hovered, "natural")
            separator: false
            MacComboBox {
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

    // ---- More Gestures -----------------------------------------------------------------------------------
    SettingsGroup {
        visible: !!page.pad && page.tab === 2
        SettingsRow {
            label: i18n("Swipe between full-screen applications")
            highlightOnHover: true
            onHoveredChanged: page.hover(hovered, "fullscreen")
            // KWin's own, always on: three or four fingers move between desktops.
            QQC2.Label {
                text: i18n("Three or Four Fingers")
                opacity: 0.55
            }
        }
        SettingsRow {
            label: i18n("Notification Center")
            description: i18n("Swipe left from the right edge with two fingers")
            highlightOnHover: true
            onHoveredChanged: page.hover(hovered, "nc")
            MacSwitch {
                checked: !!page.gestures.NotificationCenter
                onToggled: page.setGesture("NotificationCenter", checked)
            }
        }
        SettingsRow {
            label: i18n("Mission Control")
            highlightOnHover: true
            onHoveredChanged: page.hover(hovered, "mission")
            MacComboBox {
                // Four fingers is KWin's own Overview, always there.
                readonly property var choices: [3, 4]
                model: [i18n("Swipe Up with Three Fingers"), i18n("Swipe Up with Four Fingers")]
                currentIndex: Math.max(0, choices.indexOf(page.gestures.MissionControl))
                onActivated: page.setGesture("MissionControl", choices[currentIndex])
            }
        }
        SettingsRow {
            label: i18n("App Exposé")
            highlightOnHover: true
            onHoveredChanged: page.hover(hovered, "expose")
            MacComboBox {
                readonly property var choices: [0, 3]
                model: [i18n("Off"), i18n("Swipe Down with Three Fingers")]
                currentIndex: Math.max(0, choices.indexOf(page.gestures.AppExpose))
                onActivated: page.setGesture("AppExpose", choices[currentIndex])
            }
        }
        SettingsRow {
            label: i18n("Launchpad")
            description: i18n("Pinch with thumb and three fingers")
            highlightOnHover: true
            onHoveredChanged: page.hover(hovered, "launchpad")
            MacSwitch {
                checked: !!page.gestures.Launchpad
                onToggled: page.setGesture("Launchpad", checked)
            }
        }
        SettingsRow {
            label: i18n("Show Desktop")
            description: i18n("Spread with thumb and three fingers")
            highlightOnHover: true
            onHoveredChanged: page.hover(hovered, "desktop")
            separator: false
            MacSwitch {
                checked: !!page.gestures.ShowDesktop
                onToggled: page.setGesture("ShowDesktop", checked)
            }
        }
    }

    // As on macOS, under the settings on the right.
    RowLayout {
        Layout.fillWidth: true
        Layout.topMargin: 8
        visible: !!page.pad
        Item { Layout.fillWidth: true }
        QQC2.Button {
            text: i18n("Set Up Bluetooth Trackpad…")
            onClicked: applicationWindow().openPage("bluetooth")
        }
    }
}
