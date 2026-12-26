// SPDX-License-Identifier: GPL-3.0-or-later
// Sound, laid out as on macOS: Sound Effects first, then Output & Input with
// a two-part switch and a Name / Type table of devices; output volume, mute
// and balance under the outputs, input volume and level under the inputs. Backed by PipeWire through Plasma's audio library, so
// Control Center's Sound module and this page agree.
import QtQuick
import QtQuick.Controls as QQC2
import QtQuick.Dialogs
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
    // "Alert sound", as on macOS: one of MangoOS's alert sounds, played for
    // every beep and alert. The MangoOS theme's own is Pebble. Another one
    // makes a small personal theme, MangoOS-Alert in ~/.local/share/sounds:
    // the chosen alert under the beep and alert names, everything else
    // inherited from the theme in use, so KDE apps play it too. (The sound
    // theme itself is chosen in Linux > Sound Theme.) "Choose your own audio
    // file..." converts any sound file to the alert (the first 5 seconds).
    readonly property var alerts: ["Boop", "Breeze", "Bubble", "Crystal", "Funky", "Heroine", "Jump",
                                   "Pebble", "Pluck", "Sonar", "Sonumi", "Submerge", "Tink"]
    readonly property string defaultAlert: "Pebble"
    property string alert: ""           // "" when another theme's own alert is in use; "Custom" for your own
    property string customName: ""      // your own file's name, as listed
    readonly property var menuItems: page.alerts.concat(page.customName ? [page.customName] : [], [i18n("Choose your own audio file…")])
    readonly property int menuIndex: page.alert === "Custom" ? page.alerts.length : page.alerts.indexOf(page.alert)
    property string themeName: ""       // that theme's name, shown instead
    property bool startupSound: false
    function readEffects() {
        const theme = host.readConfig("kdeglobals", "Sounds", "Theme", "MangoOS");
        // Your own file stays listed once chosen, whichever alert is in use.
        host.runAsync("sh", ["-c", "d=\"$HOME/.local/share/sounds/MangoOS-Alert\"; [ -f \"$d/custom.oga\" ] && cat \"$d/custom.name\""],
                      (code, out) => page.customName = code === 0 ? out.trim() : "");
        if (theme === "MangoOS") {
            page.alert = page.defaultAlert;
        } else {
            host.runAsync("sh", ["-c", "for d in \"$HOME/.local/share/sounds/$1\" \"/usr/share/sounds/$1\"; do [ -f \"$d/index.theme\" ] && { sed -n 's/^X-MangoOS-Alert=//p;s/^Name=/NAME=/p' \"$d/index.theme\"; exit; }; done", "sh", theme],
                (code, out) => {
                    const lines = out.split("\n").filter(l => l);
                    const chosen = lines.find(l => !l.startsWith("NAME="));
                    const name = lines.find(l => l.startsWith("NAME="));
                    page.alert = chosen && (page.alerts.includes(chosen) || chosen === "Custom") ? chosen : "";
                    page.themeName = name ? name.slice(5) : theme;
                });
        }
        // The startup chime plays before anyone logs in; it's on unless
        // /etc/mangoos/startup-chime says "off".
        host.runAsync("cat", ["/etc/mangoos/startup-chime"], (code, out) => page.startupSound = out.trim() !== "off");
    }
    // Plays an alert as alerts play ("event" role), so the Alert volume
    // applies to it; with no name, the theme's own alert.
    function preview(name) {
        if (name === "Custom")
            host.runAsync("sh", ["-c", "exec paplay --property=media.role=event \"$HOME/.local/share/sounds/MangoOS-Alert/custom.oga\""], () => {});
        else if (name)
            host.runAsync("sh", ["-c", "for d in \"$HOME/.local/share/sounds/MangoOS\" /usr/share/sounds/MangoOS; do f=\"$d/stereo/mangoos-alert-$1.oga\"; [ -f \"$f\" ] && exec paplay --property=media.role=event \"$f\"; done", "sh", name.toLowerCase()], () => {});
        else
            host.runAsync("sh", ["-c", "t=$(kreadconfig6 --file kdeglobals --group Sounds --key Theme); for d in \"$HOME/.local/share/sounds/$t\" \"/usr/share/sounds/$t\"; do for n in bell dialog-warning; do f=$(ls \"$d\"/stereo/$n.* 2>/dev/null | head -1); [ -n \"$f\" ] && exec paplay --property=media.role=event \"$f\"; done; done"], () => {});
    }
    function setAlert(name) {
        page.alert = name;
        host.runAsync("sh", ["-c", page.alertScript, "sh", name.toLowerCase(), name === page.defaultAlert ? "default" : "", ""],
                      () => page.preview(name));
    }
    function setCustomAlert(url) {
        const file = decodeURIComponent(String(url).replace(/^file:\/\//, ""));
        host.runAsync("sh", ["-c", page.alertScript, "sh", "custom", "", file], (code) => {
            if (code !== 0) { page.readEffects(); return; }
            page.customName = file.split("/").pop().replace(/\.[^.]*$/, "");
            page.alert = "Custom";
            page.preview("Custom");
        });
    }
    // $1 the alert (lower case) or "custom", $2 "default" when it's the MangoOS
    // theme's own, $3 your own file for "custom" (converted to custom.oga).
    readonly property string alertScript: `
        t="$HOME/.local/share/sounds/MangoOS-Alert"
        base=$(kreadconfig6 --file kdeglobals --group Sounds --key Theme)
        [ "$base" = MangoOS-Alert ] && base=$(sed -n "s/^Inherits=//p" "$t/index.theme" 2>/dev/null)
        [ -n "$base" ] || base=MangoOS
        if [ "$2" = default ] && [ "$base" = MangoOS ]; then
            rm -rf "$t/stereo" "$t/index.theme"     # your own file (custom.*) stays listed
            exec kwriteconfig6 --notify --file kdeglobals --group Sounds --key Theme MangoOS
        fi
        mkdir -p "$t"
        custom=$(cat "$t/custom.name" 2>/dev/null)
        src=
        if [ "$1" = custom ] && [ -z "$3" ]; then
            src="$t/custom.oga"                     # your own file, chosen again
        elif [ "$1" = custom ]; then
            ffmpeg -v error -y -i "$3" -map 0:a:0 -t 5 -ar 48000 -ac 2 \
                -af "afade=t=out:st=4.9:d=0.1" -c:a libvorbis -q:a 6 "$t/custom.new.oga" || { rm -f "$t/custom.new.oga"; exit 1; }
            mv "$t/custom.new.oga" "$t/custom.oga"
            custom=$(basename "$3"); custom=\${custom%.*}
            printf "%s\n" "$custom" > "$t/custom.name"
            src="$t/custom.oga"
        else
            for d in "$HOME/.local/share/sounds/MangoOS" /usr/share/sounds/MangoOS; do
                [ -f "$d/stereo/mangoos-alert-$1.oga" ] && { src="$d/stereo/mangoos-alert-$1.oga"; break; }
            done
        fi
        [ -n "$src" ] && [ -f "$src" ] || exit 1
        mkdir -p "$t/stereo" && rm -f "$t/stereo/"*
        for n in bell bell-window-system theme-demo dialog-warning dialog-warning-auth dialog-error \
                 dialog-error-serious dialog-error-critical dialog-information dialog-question \
                 window-attention window-question completion-fail; do
            cp "$src" "$t/stereo/$n.oga"
        done
        A=$(echo "$1" | sed "s/^./\\U&/")
        N=$A; [ "$1" = custom ] && N=$custom
        printf "[Sound Theme]\nName=MangoOS (alert: %s)\nComment=The alert sound chosen in System Settings, the rest from %s\nInherits=%s\nDirectories=stereo\nX-MangoOS-Alert=%s\n\n[stereo]\nOutputProfile=stereo\n" \
            "$N" "$base" "$base" "$A" > "$t/index.theme"
        kwriteconfig6 --notify --file kdeglobals --group Sounds --key Theme MangoOS-Alert`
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
                    model: page.menuItems
                    currentIndex: page.menuIndex
                    displayText: page.alert === "Custom" ? page.customName : (page.alert || page.themeName)
                    onActivated: (i) => {
                        if (i < page.alerts.length) page.setAlert(page.alerts[i]);
                        else if (i === page.menuItems.length - 1) customDialog.open();
                        else page.setAlert("Custom");
                        currentIndex = Qt.binding(() => page.menuIndex);
                    }
                }
                QQC2.Button {
                    icon.name: "media-playback-start-symbolic"
                    display: QQC2.AbstractButton.IconOnly
                    flat: true
                    QQC2.ToolTip.text: i18n("Play")
                    QQC2.ToolTip.visible: hovered
                    onClicked: page.preview(page.alert)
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
                    onPressedChanged: if (!pressed) page.preview(page.alert)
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

    FileDialog {
        id: customDialog
        title: i18n("Choose an Alert Sound")
        nameFilters: [i18n("Sound files (*.aiff *.aif *.wav *.mp3 *.m4a *.ogg *.oga *.opus *.flac *.caf)"), i18n("All files (*)")]
        onAccepted: page.setCustomAlert(selectedFile)
    }
}
