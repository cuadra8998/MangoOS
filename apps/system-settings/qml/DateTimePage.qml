// SPDX-License-Identifier: GPL-3.0-or-later
// General > Date & Time, as on macOS Tahoe: set automatically (network
// time), the date and time (settable when not automatic) and the time
// zone. Uses systemd's timedated; changes ask for the administrator
// password, as on macOS.
import QtQuick
import QtQuick.Controls as QQC2
import QtQuick.Layouts
import org.kde.kirigami as Kirigami

SettingsPage {
    id: page
    title: i18n("Date & Time")

    property bool automatic: true
    property string zone: ""
    property var zones: []
    property date now: new Date()
    Timer { interval: 1000; running: true; repeat: true; onTriggered: page.now = new Date() }

    function parse(out) {
        for (const line of out.split("\n")) {
            const [key, value] = line.split("=");
            if (key === "Timezone") page.zone = value;
            if (key === "NTP") page.automatic = value === "yes";
        }
    }
    function read() {
        host.runAsync("timedatectl", ["show", "-p", "Timezone", "-p", "NTP"], (code, out) => page.parse(out));
    }
    Component.onCompleted: {
        // The first read before the page shows: it opens on the real state.
        parse(host.runText("timedatectl", ["show", "-p", "Timezone", "-p", "NTP"]));
        host.runAsync("timedatectl", ["list-timezones"], (code, out) => page.zones = out.split("\n").filter(z => z));
    }

    SettingsGroup {
        SettingsRow {
            label: i18n("Set time and date automatically")
            description: i18n("Uses network time servers")
            MacSwitch {
                id: ntpSwitch
                checked: page.automatic
                onToggled: host.runAsync("timedatectl", ["set-ntp", checked ? "true" : "false"], () => {
                    ntpSwitch.checked = Qt.binding(() => page.automatic);
                    page.read();
                })
            }
        }
        SettingsRow {
            label: i18n("Date and time")
            separator: false
            RowLayout {
                spacing: 10
                QQC2.Label {
                    text: Qt.formatDateTime(page.now, Qt.locale().dateTimeFormat(Locale.ShortFormat))
                    opacity: 0.7
                }
                QQC2.Button {
                    visible: !page.automatic
                    text: i18n("Set…")
                    onClicked: { setDialog.prepare(); setDialog.open(); }
                }
            }
        }
    }

    SettingsGroup {
        SettingsRow {
            label: i18n("Time zone")
            separator: false
            MacComboBox {
                implicitWidth: 240
                model: page.zones
                currentIndex: page.zones.indexOf(page.zone)
                onActivated: host.runAsync("timedatectl", ["set-timezone", page.zones[currentIndex]], () => page.read())
            }
        }
    }

    // Manual date and time (only when not automatic).
    Kirigami.Dialog {
        id: setDialog
        title: i18n("Set Date and Time")
        standardButtons: Kirigami.Dialog.Cancel | Kirigami.Dialog.Ok
        padding: Kirigami.Units.largeSpacing
        function pad(n) { return (n < 10 ? "0" : "") + n; }
        function prepare() {
            const d = new Date();
            dateField.text = d.getFullYear() + "-" + pad(d.getMonth() + 1) + "-" + pad(d.getDate());
            timeField.text = pad(d.getHours()) + ":" + pad(d.getMinutes());
        }
        onAccepted: host.runAsync("timedatectl", ["set-time", dateField.text + " " + timeField.text + ":00"], () => page.read())
        GridLayout {
            columns: 2
            QQC2.Label { text: i18n("Date") }
            QQC2.TextField { id: dateField; placeholderText: "YYYY-MM-DD"; inputMask: "9999-99-99" }
            QQC2.Label { text: i18n("Time") }
            QQC2.TextField { id: timeField; placeholderText: "HH:MM"; inputMask: "99:99" }
        }
    }
}
