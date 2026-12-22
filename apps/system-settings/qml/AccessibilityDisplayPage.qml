// SPDX-License-Identifier: GPL-3.0-or-later
// Accessibility > Display, as in macOS 26: its Pointer section. Shake to
// locate is KWin's Shake Cursor effect, the size is KDE's pointer size, and
// the outline and fill colours make a recoloured copy of the pointer theme
// (mangoos-pointer), reset to macOS's white outline and black fill.
import QtQuick
import QtQuick.Controls as QQC2
import QtQuick.Layouts
import org.kde.kirigami as Kirigami

SettingsPage {
    id: page
    title: i18n("Display")

    readonly property var pointerCommand: ["-c", "PATH=\"$HOME/.local/bin:$PATH\"; exec \"$(command -v mangoos-pointer || echo /usr/libexec/mangoos-pointer)\" \"$@\"", "mangoos-pointer"]
    property color outline: "#ffffff"
    property color fill: "#000000"
    // Which well the Colors panel is editing: "outline", "fill" or "".
    property string editing: ""
    property bool shake: true
    property int pointerSize: 24

    function hex(c) {
        const h = v => ("0" + Math.round(v * 255).toString(16)).slice(-2);
        return "#" + h(c.r) + h(c.g) + h(c.b);
    }
    function readPointer() {
        host.runAsync("sh", pointerCommand.concat(["get"]), (code, out) => {
            try {
                const s = JSON.parse(out);
                outline = s.outline;
                fill = s.fill;
            } catch (e) {}
        });
    }
    Component.onCompleted: {
        readPointer();
        shake = host.readConfig("kwinrc", "Plugins", "shakecursorEnabled", "true") !== "false";
        pointerSize = parseInt(host.readConfig("kcminputrc", "Mouse", "cursorSize", "24")) || 24;
    }
    Component.onDestruction: if (colors.visible) colors.close()

    // One remake at a time: colours picked meanwhile (dragging in the wheel
    // sends many) are made together once it is done.
    property bool applying: false
    property bool again: false
    function applyColours() {
        if (applying) { again = true; return; }
        applying = true;
        host.runAsync("sh", pointerCommand.concat(["set", hex(outline), hex(fill)]), () => {
            applying = false;
            if (again) { again = false; applyColours(); }
        });
    }
    function resetColours() {
        again = false;
        outline = "#ffffff";
        fill = "#000000";
        if (colors.visible) colors.currentColor = editing === "fill" ? fill : outline;
        host.runAsync("sh", pointerCommand.concat(["reset"]), () => {});
    }
    function openColors(which) {
        editing = which;
        colors.openFor(which === "fill" ? fill : outline);
    }

    ColorsPanel {
        id: colors
        host: page.host
        transientParent: page.Window.window
        onPicked: c => {
            if (page.editing === "fill") page.fill = c;
            else if (page.editing === "outline") page.outline = c;
            else return;
            page.applyColours();
        }
        onVisibleChanged: if (!visible) page.editing = ""
    }

    SettingsGroup {
        title: i18n("Pointer")
        SettingsRow {
            label: i18n("Shake mouse pointer to locate")
            MacSwitch {
                checked: page.shake
                onToggled: {
                    page.shake = checked;
                    page.host.writeConfig("kwinrc", "Plugins", "shakecursorEnabled", checked ? "true" : "false");
                    if (checked) page.host.kwinLoadEffect("shakecursor");
                    else page.host.kwinUnloadEffect("shakecursor");
                }
            }
        }
        SettingsRow {
            label: i18n("Pointer size")
            separator: false
            // Normal to Large, as on macOS: KDE's 24-pixel pointer to 72.
            MacSlider {
                from: 24; to: 72
                stepSize: 8
                ticks: 7
                value: page.pointerSize
                leftText: i18n("Normal"); rightText: i18n("Large")
                onMoved: v => {
                    if (Math.round(v) === page.pointerSize) return;
                    page.pointerSize = Math.round(v);
                    // KWin reloads the pointer on KDE's "cursor changed" notice
                    // (KGlobalSettings ChangeCursor = 5), as the Cursors page sends.
                    page.host.launch("sh", ["-c", "kwriteconfig6 --file kcminputrc --group Mouse --key cursorSize \"$1\" && "
                                            + "dbus-send --session --type=signal /KGlobalSettings org.kde.KGlobalSettings.notifyChange int32:5 int32:0",
                                            "sh", String(page.pointerSize)]);
                }
            }
        }
    }
    SettingsGroup {
        SettingsRow {
            label: i18n("Pointer outline color")
            implicitHeight: 44   // macOS 26: the colour rows are taller than plain ones
            ColorWell {
                color: page.outline
                active: page.editing === "outline" && colors.visible
                onClicked: page.openColors("outline")
            }
        }
        SettingsRow {
            label: i18n("Pointer fill color")
            implicitHeight: 44   // macOS 26: the colour rows are taller than plain ones
            ColorWell {
                color: page.fill
                active: page.editing === "fill" && colors.visible
                onClicked: page.openColors("fill")
            }
        }
        SettingsRow {
            separator: false
            implicitHeight: 44
            QQC2.Button {
                text: i18n("Reset Colors")
                onClicked: page.resetColours()
            }
        }
    }
}
