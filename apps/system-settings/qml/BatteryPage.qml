// SPDX-License-Identifier: GPL-3.0-or-later
// Battery, laid out as on macOS: "Charging: 64%" under the title, Low Power
// Mode, Battery Health and Charging (with info), then Last 24 Hours / Last
// 10 Days with the battery level chart (green bars, a charging strip below)
// and the time the computer was awake. Low Power Mode is KDE's power
// manager choosing the power-saver profile; the history is UPower's and the
// system journal's.
import QtQuick
import QtQuick.Controls as QQC2
import QtQuick.Layouts
import org.kde.kirigami as Kirigami

SettingsPage {
    id: page
    title: i18n("Battery")

    readonly property string sysfs: {
        const name = host.runText("sh", ["-c", "ls /sys/class/power_supply | grep -m1 '^BAT'"]);
        return name ? "/sys/class/power_supply/" + name : "";
    }
    function sys(file) { return sysfs ? host.runText("cat", [sysfs + "/" + file]) : ""; }

    property int level: 0
    property string status: ""
    property int health: 100
    property int cycles: 0
    property int limit: 100
    property var history: []          // [{ t, level, charging }], oldest first
    property var awake: []            // minutes per bin
    property int range: 0             // 0: 24 hours, 1: 10 days
    readonly property int bins: range === 0 ? 24 : 10
    readonly property int binSeconds: range === 0 ? 3600 : 86400
    property real now: Date.now() / 1000

    function read() {
        now = Date.now() / 1000;
        level = Number(sys("capacity")) || 0;
        status = sys("status");
        const full = Number(sys("charge_full") || sys("energy_full"));
        const design = Number(sys("charge_full_design") || sys("energy_full_design"));
        health = full && design ? Math.min(100, Math.round(full / design * 100)) : 100;
        cycles = Number(sys("cycle_count")) || 0;
        limit = Number(sys("charge_control_end_threshold")) || 100;
        onBattery = profile("Battery");
        onAdapter = profile("AC");
        const device = "/org/freedesktop/UPower/devices/" + (sysfs ? "battery_" + sysfs.split("/").pop() : "DisplayDevice");
        host.runAsync("gdbus", ["call", "--system", "--dest", "org.freedesktop.UPower", "--object-path", device,
                                "--method", "org.freedesktop.UPower.Device.GetHistory", "charge", String(bins * binSeconds), "500"], (code, out) => {
            const points = [];
            const re = /\(\s*(?:uint32\s+)?(\d+),\s*([\d.]+),\s*(?:uint32\s+)?(\d+)\)/g;
            let m;
            while ((m = re.exec(out)) !== null)
                if (Number(m[3]) !== 0)   // 0: no reading
                    points.push({ t: Number(m[1]), level: Number(m[2]), charging: Number(m[3]) === 1 || Number(m[3]) === 4 });
            page.history = points.sort((a, b) => a.t - b.t);
        });
        Qt.callLater(() => page.awake = host.awakeMinutes(bins, binSeconds));
    }
    onRangeChanged: read()
    Component.onCompleted: read()
    Timer { interval: 60000; running: true; repeat: true; onTriggered: page.read() }

    // "Charging: 64%" under the title, as on macOS (the window's toolbar shows it).
    readonly property string subtitle: (status === "Charging" ? i18n("Charging") : status === "Full" ? i18n("Fully charged") : i18n("Battery")) + ": " + level + "%"

    // ---- Low Power Mode ------------------------------------------------------------------
    property string onBattery: ""
    property string onAdapter: ""
    function profile(source) {
        return host.runText("kreadconfig6", ["--file", "powerdevilrc", "--group", source, "--group", "Performance", "--key", "PowerProfile"]);
    }
    function writeProfile(source, value, then) {
        host.runAsync("kwriteconfig6", ["--file", "powerdevilrc", "--group", source, "--group", "Performance", "--key", "PowerProfile", value], then);
    }
    readonly property var lowPowerChoices: [
        { name: i18n("Never"), battery: "", adapter: "" },
        { name: i18n("Always"), battery: "power-saver", adapter: "power-saver" },
        { name: i18n("Only on Battery"), battery: "power-saver", adapter: "" },
        { name: i18n("Only on Power Adapter"), battery: "", adapter: "power-saver" },
    ]
    function setLowPower(choice) {
        onBattery = choice.battery;
        onAdapter = choice.adapter;
        writeProfile("Battery", choice.battery, () => writeProfile("AC", choice.adapter, () =>
            // The power manager picks it up and applies it for the current source.
            host.runAsync("qdbus-qt6", ["org.kde.Solid.PowerManagement", "/org/kde/Solid/PowerManagement", "org.kde.Solid.PowerManagement.reparseConfiguration"], () =>
                host.launch("qdbus-qt6", ["org.kde.Solid.PowerManagement", "/org/kde/Solid/PowerManagement", "org.kde.Solid.PowerManagement.refreshStatus"]))));
    }

    SettingsGroup {
        SettingsRow {
            label: i18n("Low Power Mode")
            separator: false
            MacComboBox {
                implicitWidth: 200
                model: page.lowPowerChoices.map(c => c.name)
                currentIndex: Math.max(0, page.lowPowerChoices.findIndex(c => c.battery === (page.onBattery === "power-saver" ? "power-saver" : "")
                                                                          && c.adapter === (page.onAdapter === "power-saver" ? "power-saver" : "")))
                onActivated: page.setLowPower(page.lowPowerChoices[currentIndex])
            }
        }
    }

    // ---- Health and charging -----------------------------------------------------------------
    // macOS's circled "i".
    component InfoButton: QQC2.AbstractButton {
        id: info
        implicitWidth: 22; implicitHeight: 22
        hoverEnabled: true
        contentItem: Item {}
        background: Rectangle {
            radius: width / 2
            color: info.down ? Qt.rgba(0.5, 0.5, 0.5, 0.2) : "transparent"
            border.width: 1.2
            border.color: Qt.rgba(Kirigami.Theme.textColor.r, Kirigami.Theme.textColor.g, Kirigami.Theme.textColor.b, info.hovered ? 0.8 : 0.5)
            QQC2.Label {
                anchors.centerIn: parent
                text: "i"
                font.family: "serif"
                font.italic: false
                font.pixelSize: 13
                font.weight: Font.DemiBold
                opacity: info.hovered ? 0.9 : 0.6
            }
        }
    }
    SettingsGroup {
        SettingsRow {
            label: i18n("Battery Health")
            RowLayout {
                spacing: 6
                QQC2.Label {
                    text: page.health >= 80 ? i18n("Normal") : i18n("Service Recommended")
                    color: page.health >= 80 ? Kirigami.Theme.textColor : Kirigami.Theme.negativeTextColor
                    opacity: page.health >= 80 ? 0.6 : 1
                }
                InfoButton { onClicked: healthDialog.open() }
            }
        }
        SettingsRow {
            label: i18n("Charging")
            separator: false
            InfoButton { onClicked: chargingDialog.open() }
        }
    }
    Kirigami.PromptDialog {
        id: healthDialog
        title: i18n("Battery Health")
        subtitle: i18n("Maximum capacity: %1%", page.health) + "\n"
            + (page.cycles > 0 ? i18n("Cycle count: %1", page.cycles) + "\n" : "")
            + (page.health >= 80 ? i18n("Your battery is functioning normally.")
                                 : i18n("Your battery holds noticeably less charge than when it was new. It may need replacing."))
        standardButtons: Kirigami.Dialog.Ok
    }
    Kirigami.PromptDialog {
        id: chargingDialog
        title: i18n("Charging")
        subtitle: page.limit < 100
            ? i18n("Charging stops at %1% to help your battery last longer.", page.limit)
            : i18n("Your battery charges to 100%. Limiting the charge to 80% helps the battery last longer when you keep your computer plugged in.")
        standardButtons: Kirigami.Dialog.Close
        customFooterActions: [
            Kirigami.Action {
                text: i18n("Charging Options…")
                onTriggered: { chargingDialog.close(); applicationWindow().openSubpage("kcm_powerdevilprofilesconfig", i18n("Charging")); }
            }
        ]
    }

    // ---- Charts --------------------------------------------------------------------------------------
    // Bin edges and labels: hours (6, 9, 12 A, 3 P...) or days (Mon, Tue...).
    readonly property real chartStart: now - bins * binSeconds
    function binLabel(i) {
        const d = new Date((chartStart + i * binSeconds) * 1000);
        if (range === 1) return Qt.locale().dayName(d.getDay(), Locale.ShortFormat);
        const h = d.getHours();
        if (h % 3 !== 0) return "";
        return h === 0 ? i18n("12 A") : h === 12 ? i18n("12 P") : String(h % 12);
    }
    // Battery level: the last reading in each bin (carried forward when none).
    readonly property var levelBars: {
        const out = [];
        let last = null;
        for (let i = 0; i < bins; ++i) {
            const b0 = chartStart + i * binSeconds, b1 = b0 + binSeconds;
            const inBin = history.filter(p => p.t > b0 && p.t <= b1);
            if (inBin.length) last = inBin[inBin.length - 1];
            out.push({ value: last ? last.level : 0, charging: inBin.some(p => p.charging), known: !!last });
        }
        return out;
    }

    component Chart: ColumnLayout {
        id: chart
        property string heading
        property var values: []        // numbers
        property var charging: []      // bools (the strip under the bars)
        property real maximum: 100
        property var axis: []          // right-side labels, top to bottom
        property color barColour: "#30d158"
        spacing: 4
        QQC2.Label { text: chart.heading; font.weight: Font.DemiBold }
        RowLayout {
            Layout.fillWidth: true
            spacing: 8
            ColumnLayout {
                Layout.fillWidth: true
                spacing: 2
                Item {
                    id: plot
                    Layout.fillWidth: true
                    implicitHeight: 120
                    // Guide lines at the axis values.
                    Repeater {
                        model: chart.axis.length
                        delegate: Rectangle {
                            required property int index
                            width: plot.width; height: 1
                            y: Math.round((plot.height - 1) * index / Math.max(1, chart.axis.length - 1))
                            color: Qt.rgba(0.5, 0.5, 0.5, 0.2)
                        }
                    }
                    Row {
                        anchors.fill: parent
                        spacing: 3
                        Repeater {
                            model: chart.values
                            delegate: Item {
                                required property var modelData
                                required property int index
                                width: (plot.width - 3 * (chart.values.length - 1)) / chart.values.length
                                height: plot.height
                                // Dashed hour lines every 3 bars, as macOS draws them.
                                Rectangle {
                                    visible: page.binLabel(index) !== ""
                                    x: -2; width: 1; height: parent.height
                                    color: Qt.rgba(0.5, 0.5, 0.5, 0.25)
                                }
                                Rectangle {
                                    anchors.bottom: parent.bottom
                                    width: parent.width
                                    height: parent.height * Math.min(1, modelData / chart.maximum)
                                    radius: 1.5
                                    color: chart.barColour
                                }
                            }
                        }
                    }
                }
                // The charging strip, with a bolt over the longest charge.
                Row {
                    visible: chart.charging.length > 0
                    Layout.fillWidth: true
                    spacing: 3
                    Repeater {
                        model: chart.charging
                        delegate: Rectangle {
                            required property var modelData
                            width: (plot.width - 3 * (chart.charging.length - 1)) / chart.charging.length
                            height: 5
                            radius: 2.5
                            color: modelData ? "#30d158" : "transparent"
                        }
                    }
                }
                // Time axis.
                Row {
                    Layout.fillWidth: true
                    spacing: 3
                    Repeater {
                        model: chart.values.length
                        delegate: QQC2.Label {
                            required property int index
                            width: (plot.width - 3 * (chart.values.length - 1)) / chart.values.length
                            text: page.binLabel(index)
                            opacity: 0.55
                            font.pointSize: Kirigami.Theme.smallFont.pointSize
                            clip: false
                        }
                    }
                }
            }
            // Value axis on the right.
            ColumnLayout {
                Layout.alignment: Qt.AlignTop
                Layout.preferredHeight: 120
                spacing: 0
                Repeater {
                    model: chart.axis
                    delegate: QQC2.Label {
                        required property string modelData
                        required property int index
                        Layout.fillHeight: index > 0
                        verticalAlignment: Text.AlignBottom
                        text: modelData
                        opacity: 0.55
                        font.pointSize: Kirigami.Theme.smallFont.pointSize
                    }
                }
            }
        }
    }

    SettingsGroup {
        // Last 24 Hours | Last 10 Days, full width as on macOS.
        Item {
            Layout.fillWidth: true
            implicitHeight: 44
            Rectangle {
                anchors.fill: parent
                anchors.margins: 10
                radius: 7
                color: Qt.rgba(0.5, 0.5, 0.5, 0.15)
                Row {
                    anchors.fill: parent
                    Repeater {
                        model: [i18n("Last 24 Hours"), i18n("Last 10 Days")]
                        delegate: Rectangle {
                            required property string modelData
                            required property int index
                            width: parent.width / 2; height: parent.height
                            radius: 6
                            color: page.range === index ? Kirigami.Theme.highlightColor : "transparent"
                            QQC2.Label {
                                anchors.centerIn: parent
                                text: parent.modelData
                                color: page.range === parent.index ? Kirigami.Theme.highlightedTextColor : Kirigami.Theme.textColor
                            }
                            TapHandler { onTapped: page.range = parent.index }
                        }
                    }
                }
            }
        }
        Chart {
            Layout.fillWidth: true
            Layout.margins: 12
            heading: i18n("Battery Level")
            values: page.levelBars.map(b => b.value)
            charging: page.levelBars.map(b => b.charging)
            maximum: 100
            axis: ["100%", "50%", "0%"]
        }
        Chart {
            Layout.fillWidth: true
            Layout.margins: 12
            Layout.topMargin: 4
            readonly property real topValue: page.range === 0 ? 60 : 1440
            heading: i18n("Awake Time")
            values: page.awake
            maximum: topValue
            axis: page.range === 0 ? ["60m", "30m", "0m"] : ["24h", "12h", "0h"]
            barColour: Kirigami.Theme.highlightColor
        }
    }

    RowLayout {
        Layout.alignment: Qt.AlignRight
        Layout.topMargin: 6
        QQC2.Button {
            text: i18n("Options…")
            onClicked: applicationWindow().openSubpage("kcm_powerdevilprofilesconfig", i18n("Options"))
        }
    }
}
