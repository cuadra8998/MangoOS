// SPDX-License-Identifier: GPL-3.0-or-later
// Mouse, as on macOS Tahoe: tracking speed, natural scrolling, secondary
// click, double-click speed, scrolling speed, and Advanced… (pointer
// acceleration). Settings go to every connected mouse through KWin, which
// remembers them per mouse; double-click speed is system-wide.
import QtQuick
import QtQuick.Controls as QQC2
import QtQuick.Layouts
import org.kde.kirigami as Kirigami

SettingsPage {
    id: page
    title: i18n("Mouse")

    property var mice: []
    function reload() {
        const all = host.inputDevices();
        // A trackpad also shows up as a "mouse" with the same ids: leave those out.
        const pads = all.filter(d => d.touchpad).map(d => d.vendor + ":" + d.product);
        mice = all.filter(d => !d.touchpad && !pads.includes(d.vendor + ":" + d.product));
    }
    Component.onCompleted: reload()
    // Reconnected or new mice while the page is open.
    Timer { interval: 3000; repeat: true; running: page.visible; onTriggered: page.reload() }

    readonly property var first: mice.length ? mice[0] : null
    function setAll(property, value) {
        mice.forEach(m => host.setInputDevice(m.path, property, value));
        Qt.callLater(reload);
    }

    // Double-click speed (kdeglobals, ms between clicks): macOS's Slow … Fast.
    property int doubleClick: Number(host.runText("kreadconfig6", ["--file", "kdeglobals", "--group", "KDE", "--key", "DoubleClickInterval", "--default", "400"]).trim()) || 400
    function setDoubleClick(ms) {
        doubleClick = ms;
        host.runAsync("kwriteconfig6", ["--file", "kdeglobals", "--group", "KDE", "--key", "DoubleClickInterval", "--notify", String(ms)], () => {});
    }

    // ---- No mouse --------------------------------------------------------------------------------------
    SettingsGroup {
        visible: !page.first
        Item {
            Layout.fillWidth: true
            implicitHeight: 120
            ColumnLayout {
                anchors.centerIn: parent
                spacing: 8
                Kirigami.Icon { Layout.alignment: Qt.AlignHCenter; implicitWidth: 48; implicitHeight: 48; source: "input-mouse"; opacity: 0.6 }
                QQC2.Label { Layout.alignment: Qt.AlignHCenter; text: i18n("No mouse connected"); font.weight: Font.DemiBold }
                QQC2.Label { Layout.alignment: Qt.AlignHCenter; text: i18n("Connect a mouse to change its settings."); opacity: 0.6 }
            }
        }
    }

    // ---- Settings ----------------------------------------------------------------------------------------
    SettingsGroup {
        visible: !!page.first
        SettingsRow {
            label: i18n("Tracking speed")
            MacSlider {
                from: -1; to: 1
                value: page.first ? page.first.pointerAcceleration : 0
                leftText: i18n("Slow"); rightText: i18n("Fast")
                onMoved: v => page.setAll("pointerAcceleration", v)
            }
        }
        SettingsRow {
            label: i18n("Natural scrolling")
            description: i18n("Content tracks finger movement")
            MacSwitch {
                checked: !!page.first && page.first.naturalScroll
                onToggled: page.setAll("naturalScroll", checked)
            }
        }
        SettingsRow {
            label: i18n("Secondary click")
            MacComboBox {
                implicitWidth: 180
                model: [i18n("Click Right Side"), i18n("Click Left Side")]
                currentIndex: page.first && page.first.leftHanded ? 1 : 0
                onActivated: page.setAll("leftHanded", currentIndex === 1)
            }
        }
        SettingsRow {
            label: i18n("Double-click speed")
            MacSlider {
                // Fast = a short gap between the clicks.
                from: 900; to: 150
                value: page.doubleClick
                leftText: i18n("Slow"); rightText: i18n("Fast")
                onMoved: v => page.setDoubleClick(Math.round(v / 10) * 10)
            }
        }
        SettingsRow {
            label: i18n("Scrolling speed")
            separator: false
            MacSlider {
                from: 0.2; to: 3
                value: page.first ? page.first.scrollFactor : 1
                leftText: i18n("Slow"); rightText: i18n("Fast")
                onMoved: v => page.setAll("scrollFactor", Math.round(v * 20) / 20)
            }
        }
    }

    RowLayout {
        Layout.fillWidth: true
        visible: !!page.first
        Item { Layout.fillWidth: true }
        QQC2.Button { text: i18n("Advanced…"); onClicked: advanced.open() }
    }

    Kirigami.Dialog {
        id: advanced
        title: i18n("Advanced")
        padding: 16
        preferredWidth: Kirigami.Units.gridUnit * 26
        standardButtons: Kirigami.Dialog.Ok
        SettingsGroup {
            SettingsRow {
                label: i18n("Pointer acceleration")
                description: i18n("The pointer moves farther when you move the mouse faster. Turn it off for precise, one-to-one movement, as in games.")
                MacSwitch {
                    enabled: !!page.first && page.first.supportsPointerAccelerationProfileFlat
                    checked: !!page.first && !page.first.pointerAccelerationProfileFlat
                    onToggled: {
                        page.setAll("pointerAccelerationProfileFlat", !checked);
                        page.setAll("pointerAccelerationProfileAdaptive", checked);
                    }
                }
            }
            SettingsRow {
                label: i18n("Middle click with both buttons")
                description: i18n("Press the left and right buttons together for a middle click")
                separator: false
                MacSwitch {
                    enabled: !!page.first && page.first.supportsMiddleEmulation
                    checked: !!page.first && page.first.middleEmulation
                    onToggled: page.setAll("middleEmulation", checked)
                }
            }
        }
    }
}
