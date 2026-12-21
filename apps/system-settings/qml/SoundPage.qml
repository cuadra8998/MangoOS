// SPDX-License-Identifier: GPL-3.0-or-later
// Sound, laid out as on macOS: Sound Effects first, then Output & Input with
// a two-part switch and a Name / Type table of devices; output volume, mute
// and balance under the outputs, input volume and level under the inputs. Backed by PipeWire through Plasma's audio library, so
// Control Center's Sound module and this page agree.
import QtQuick
import QtQuick.Controls as QQC2
import QtQuick.Layouts
import org.kde.kirigami as Kirigami
import org.kde.plasma.private.volume as Audio

SettingsPage {
    id: page
    title: i18n("Sound")

    readonly property var sink: Audio.PreferredDevice.sink
    readonly property var source: Audio.PreferredDevice.source
    property int tab: 0     // 0 Output, 1 Input
    Audio.GlobalConfig { id: audioConfig }

    function kind(name, description) {
        const n = String(name) + " " + String(description);
        if (/bluez|bluetooth/i.test(n)) return i18n("Bluetooth");
        if (/hdmi|displayport/i.test(n)) return i18n("HDMI");
        if (/usb/i.test(n)) return i18n("USB");
        if (/headphone|headset/i.test(n)) return i18n("Headphone port");
        return i18n("Built-in");
    }
    function label(device) {
        if (!device) return "";
        const port = device.ports && device.ports.length ? device.ports[device.activePortIndex] : null;
        return port && port.description ? port.description : device.description;
    }
    function unplugged(device) {
        const port = device && device.ports && device.ports.length ? device.ports[device.activePortIndex] : null;
        return !!port && port.availability === 2;
    }

    // ---- Balance: left/right from the two channel volumes ----------------------------------
    readonly property real balance: {
        const v = sink ? sink.channelVolumes : null;
        if (!v || v.length !== 2 || Math.max(v[0], v[1]) === 0) return 0;
        return v[0] >= v[1] ? -(1 - v[1] / v[0]) : 1 - v[0] / v[1];
    }
    function setBalance(b) {
        if (!sink || sink.channelVolumes.length !== 2) return;
        const vol = sink.volume;
        sink.setChannelVolume(0, Math.round(vol * (b > 0 ? 1 - b : 1)));
        sink.setChannelVolume(1, Math.round(vol * (b < 0 ? 1 + b : 1)));
    }

    // ---- Sound effects -------------------------------------------------------------------------
    property var themes: []
    property string theme: ""
    property bool startupSound: false
    function readEffects() {
        page.theme = host.readConfig("kdeglobals", "Sounds", "Theme", "ocean");
        // The startup chime plays before anyone logs in; it's on unless
        // /etc/mangoos/startup-chime says "off".
        host.runAsync("cat", ["/etc/mangoos/startup-chime"], (code, out) => page.startupSound = out.trim() !== "off");
        host.runAsync("sh", ["-c", "for d in \"$HOME/.local/share/sounds\"/* /usr/share/sounds/*; do [ -f \"$d/index.theme\" ] && printf '%s\\t%s\\n' \"$(basename \"$d\")\" \"$(sed -n 's/^Name=//p' \"$d/index.theme\" | head -1)\"; done"],
            (code, out) => {
                const seen = {};
                page.themes = out.split("\n").filter(l => l).map(l => l.split("\t")).filter(p => !seen[p[0]] && (seen[p[0]] = true))
                    .map(p => ({ id: p[0], name: p[0] === "MacTahoeLiquidKde" ? i18n("MangoOS") : (p[1] || p[0]) }));
            });
    }
    // A short preview of a theme's alert sound, played as an alert ("event"
    // role) so the Alert volume applies to it, as it does to real alerts.
    function preview(themeId) {
        host.runAsync("sh", ["-c", "for d in \"$HOME/.local/share/sounds/$1\" \"/usr/share/sounds/$1\"; do for n in bell dialog-warning message-new-instant complete; do f=$(ls \"$d\"/stereo/$n.* 2>/dev/null | grep -v license | head -1); [ -n \"$f\" ] && exec paplay --property=media.role=event \"$f\"; done; done", "sh", themeId], () => {});
    }
    function setTheme(themeId) {
        page.theme = themeId;
        host.launch("kwriteconfig6", ["--notify", "--file", "kdeglobals", "--group", "Sounds", "--key", "Theme", themeId]);
        preview(themeId);
    }
    // "Play sound on startup": MangoOS's chime at power-on, as on a Mac
    // (played by the mangoos-startup-chime service). Plasma's own login
    // sound stays off.
    function setStartupSound(on) {
        // Asks for the administrator password. The service itself always runs
        // (the boot screen waits for it), so only the sound is switched.
        host.runAsync("pkexec", ["sh", "-c", "mkdir -p /etc/mangoos && echo \"$1\" > /etc/mangoos/startup-chime", "sh", on ? "on" : "off"], () =>
            host.runAsync("cat", ["/etc/mangoos/startup-chime"], (code, out) => page.startupSound = out.trim() !== "off"));
    }
    function playStartupChime() {
        // The image installs it system-wide; a copy in the home folder wins.
        host.launch("sh", ["-c", "for f in \"$HOME/.local/share/mangoos/sounds/startup-chime.wav\" /usr/share/mangoos/sounds/startup-chime.wav; do [ -f \"$f\" ] && exec paplay \"$f\"; done"]);
    }
    // "Play user interface sound effects": KDE's sound effects on or off.
    property bool uiSounds: true
    function setUiSounds(on) {
        page.uiSounds = on;
        host.launch("kwriteconfig6", ["--notify", "--file", "kdeglobals", "--group", "Sounds", "--key", "Enable", on ? "true" : "false"]);
    }
    Component.onCompleted: {
        readEffects();
        page.uiSounds = host.readConfig("kdeglobals", "Sounds", "Enable", "true") !== "false";
    }

    // Alert volume: the volume PipeWire keeps for event (alert) sounds.
    Instantiator {
        id: eventStreams
        model: Audio.StreamRestoreModel {}
        delegate: QtObject {
            required property var model
            readonly property bool alerts: model.Name === "sink-input-by-media-role:event"
            readonly property var stream: model.PulseObject
        }
    }
    readonly property var alertStream: {
        for (let i = 0; i < eventStreams.count; ++i) {
            const o = eventStreams.objectAt(i);
            if (o && o.alerts) return o.stream;
        }
        return null;
    }

    // A macOS slider: tick marks along a thin track.
    component TickSlider: MacSliderBar {
        implicitWidth: 240
        stepSize: (to - from) / 8
        snapMode: QQC2.Slider.NoSnap
    }

    // ---- Sound Effects --------------------------------------------------------------------------
    SettingsGroup {
        title: i18n("Sound Effects")
        SettingsRow {
            label: i18n("Alert sound")
            RowLayout {
                spacing: 8
                MacComboBox {
                    implicitWidth: 180
                    model: page.themes.map(t => t.name)
                    currentIndex: page.themes.findIndex(t => t.id === page.theme)
                    onActivated: page.setTheme(page.themes[currentIndex].id)
                }
                QQC2.Button {
                    icon.name: "media-playback-start-symbolic"
                    display: QQC2.AbstractButton.IconOnly
                    flat: true
                    QQC2.ToolTip.text: i18n("Play")
                    QQC2.ToolTip.visible: hovered
                    onClicked: page.preview(page.theme)
                }
            }
        }
        SettingsRow {
            label: i18n("Alert volume")
            visible: !!page.alertStream
            RowLayout {
                spacing: 8
                Kirigami.Icon { implicitWidth: 14; implicitHeight: 14; source: "audio-volume-low-symbolic"; opacity: 0.7 }
                TickSlider {
                    from: 0; to: Audio.PulseAudio.NormalVolume
                    value: page.alertStream ? page.alertStream.volume : 0
                    onMoved: page.alertStream.volume = Math.round(value)
                    onPressedChanged: if (!pressed) page.preview(page.theme)
                }
                Kirigami.Icon { implicitWidth: 16; implicitHeight: 16; source: "audio-volume-high-symbolic"; opacity: 0.7 }
            }
        }
        SettingsRow {
            label: i18n("Play sound on startup")
            description: i18n("The chime when the computer starts up")
            RowLayout {
                spacing: 8
                QQC2.ToolButton {
                    icon.name: "media-playback-start-symbolic"
                    display: QQC2.AbstractButton.IconOnly
                    text: i18n("Play")
                    QQC2.ToolTip.text: i18n("Play the startup chime")
                    QQC2.ToolTip.visible: hovered
                    onClicked: page.playStartupChime()
                }
                MacSwitch {
                    checked: page.startupSound
                    onToggled: { const want = checked; checked = Qt.binding(() => page.startupSound); page.setStartupSound(want); }
                }
            }
        }
        SettingsRow {
            label: i18n("Play user interface sound effects")
            MacSwitch { checked: page.uiSounds; onToggled: page.setUiSounds(checked) }
        }
        SettingsRow {
            label: i18n("Play feedback when volume is changed")
            separator: false
            MacSwitch {
                checked: audioConfig.audioFeedback
                onToggled: { audioConfig.audioFeedback = checked; audioConfig.save(); }
            }
        }
    }

    // ---- Output & Input ------------------------------------------------------------------------------
    component DeviceRow: QQC2.ItemDelegate {
        id: row
        property var device
        property string name
        property string type
        property bool selected: false
        Layout.fillWidth: true
        implicitHeight: 24
        leftPadding: 10; rightPadding: 10
        topPadding: 0; bottomPadding: 0
        // macOS 26: the device in use on a grey band, not the accent
        background: Rectangle {
            color: Kirigami.Theme.textColor
            opacity: row.selected ? 0.08 : row.hovered ? 0.04 : 0
        }
        contentItem: RowLayout {
            QQC2.Label { text: row.name; Layout.fillWidth: true; Layout.preferredWidth: 3; elide: Text.ElideRight }
            QQC2.Label { text: row.type; Layout.fillWidth: true; Layout.preferredWidth: 2; elide: Text.ElideRight }
        }
        onClicked: device.default = true
    }

    SettingsGroup {
        title: i18n("Output & Input")
        // The two-part switch, full width, as on macOS.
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
                        model: [i18n("Output"), i18n("Input")]
                        delegate: Rectangle {
                            required property string modelData
                            required property int index
                            width: parent.width / 2; height: parent.height
                            radius: 6
                            color: page.tab === index ? Kirigami.Theme.highlightColor : "transparent"
                            Behavior on color { ColorAnimation { duration: 150 } }
                            QQC2.Label { anchors.centerIn: parent; text: parent.modelData; color: page.tab === parent.index ? Kirigami.Theme.highlightedTextColor : Kirigami.Theme.textColor }
                            TapHandler { onTapped: page.tab = parent.index }
                        }
                    }
                }
            }
        }
        // Table heading.
        Rectangle {
            Layout.fillWidth: true
            implicitHeight: 24
            color: "transparent"
            RowLayout {
                anchors.fill: parent
                anchors.leftMargin: 10; anchors.rightMargin: 10
                QQC2.Label { text: i18n("Name"); Layout.fillWidth: true; Layout.preferredWidth: 3; opacity: 0.7; font.pointSize: Kirigami.Theme.smallFont.pointSize }
                QQC2.Label { text: i18n("Type"); Layout.fillWidth: true; Layout.preferredWidth: 2; opacity: 0.7; font.pointSize: Kirigami.Theme.smallFont.pointSize }
            }
        }
        Repeater {
            model: page.tab === 0 ? sinks : null
            delegate: DeviceRow {
                required property var model
                visible: !!model.PulseObject && !page.unplugged(model.PulseObject)
                device: model.PulseObject
                name: page.label(model.PulseObject)
                type: page.kind(model.Name, model.Description)
                selected: model.PulseObject === page.sink
            }
        }
        Repeater {
            model: page.tab === 1 ? sources : null
            delegate: DeviceRow {
                required property var model
                // Monitors of outputs aren't microphones.
                visible: !!model.PulseObject && !String(model.Name).endsWith(".monitor") && !page.unplugged(model.PulseObject)
                device: model.PulseObject
                name: page.label(model.PulseObject)
                type: page.kind(model.Name, model.Description)
                selected: model.PulseObject === page.source
            }
        }
        Item { Layout.fillWidth: true; implicitHeight: 6 }
    }
    Audio.SinkModel { id: sinks }
    Audio.SourceModel { id: sources }

    // ---- Under the outputs: volume, mute, balance -----------------------------------------------------
    SettingsGroup {
        visible: page.tab === 0 && !!page.sink
        SettingsRow {
            label: i18n("Output volume")
            RowLayout {
                spacing: 8
                Kirigami.Icon { implicitWidth: 14; implicitHeight: 14; source: "audio-volume-low-symbolic"; opacity: 0.7 }
                TickSlider {
                    implicitWidth: 170
                    from: 0; to: Audio.PulseAudio.NormalVolume
                    value: page.sink ? page.sink.volume : 0
                    onMoved: { page.sink.volume = Math.round(value); if (value > 0) page.sink.muted = false; }
                }
                Kirigami.Icon { implicitWidth: 16; implicitHeight: 16; source: "audio-volume-high-symbolic"; opacity: 0.7 }
                QQC2.Label { text: i18n("Mute"); Layout.leftMargin: 6 }
                MacSwitch {
                    checked: !!page.sink && page.sink.muted
                    onToggled: page.sink.muted = checked
                }
            }
        }
        SettingsRow {
            label: i18n("Balance")
            visible: !!page.sink && page.sink.channelVolumes.length === 2
            separator: false
            RowLayout {
                spacing: 8
                QQC2.Label { text: i18n("Left"); opacity: 0.6 }
                TickSlider {
                    from: -1; to: 1
                    value: page.balance
                    onMoved: page.setBalance(Math.abs(value) < 0.06 ? 0 : value)
                }
                QQC2.Label { text: i18n("Right"); opacity: 0.6 }
            }
        }
    }

    // ---- Under the inputs: volume and level --------------------------------------------------------------
    SettingsGroup {
        visible: page.tab === 1 && !!page.source
        SettingsRow {
            label: i18n("Input volume")
            RowLayout {
                spacing: 8
                Kirigami.Icon { implicitWidth: 14; implicitHeight: 14; source: "microphone-sensitivity-low-symbolic"; opacity: 0.7 }
                TickSlider {
                    from: 0; to: Audio.PulseAudio.NormalVolume
                    value: page.source ? page.source.volume : 0
                    onMoved: page.source.volume = Math.round(value)
                }
                Kirigami.Icon { implicitWidth: 16; implicitHeight: 16; source: "microphone-sensitivity-high-symbolic"; opacity: 0.7 }
            }
        }
        SettingsRow {
            label: i18n("Input level")
            separator: false
            Row {
                spacing: 6
                Audio.VolumeMonitor { id: meter; target: page.tab === 1 ? page.source : null }
                Repeater {
                    model: 15
                    delegate: Rectangle {
                        required property int index
                        width: 7; height: 16; radius: 3.5
                        color: meter.volume * 15 > index ? Kirigami.Theme.highlightColor : Qt.rgba(0.5, 0.5, 0.5, 0.25)
                    }
                }
            }
        }
    }
}
