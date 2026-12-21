// SPDX-License-Identifier: GPL-3.0-or-later
// Desktop & Dock - macOS layout. The Dock settings live in mangoosrc [Dock]
// and the MangoOS Dock applies them as they change. KWin's minimize effect
// and the title bar double-click action are set here too.
import QtQuick
import QtQuick.Controls as QQC2
import QtQuick.Layouts
import org.kde.kirigami as Kirigami

SettingsPage {
    id: page
    title: i18n("Desktop & Dock")

    readonly property string genieId: host.fileExists("/usr/lib64/qt6/plugins/kwin/effects/plugins/mangoos_genie.so")
        ? "mangoos_genie" : "magiclamp"
    property bool loading: true

    function dockValue(key, fallback) { return host.readConfig("mangoosrc", "Dock", key, fallback); }
    function setDockValue(key, value) {
        if (!loading) host.writeConfig("mangoosrc", "Dock", key, String(value));
    }

    function reload() {
        loading = true;
        sizeSlider.value = Number(dockValue("IconSize", "48")) || 48;
        const magnification = Number(dockValue("Magnification", "2")) || 2;
        magnifySlider.value = magnification > 1.01 ? magnification : 1;
        autohideSwitch.checked = dockValue("Autohide", "false") === "true";
        animateSwitch.checked = dockValue("AnimateLaunch", "true") !== "false";
        indicatorSwitch.checked = dockValue("Indicators", "true") !== "false";
        minimizeBox.currentIndex = host.readConfig("kwinrc", "Plugins", "squashEnabled", "false") === "true"
            && host.readConfig("kwinrc", "Plugins", genieId + "Enabled", "false") !== "true" ? 1 : 0;
        const dbl = host.readConfig("kwinrc", "Windows", "TitlebarDoubleClickCommand", "Maximize") || "Maximize";
        // macOS's three; another of KWin's actions, set in KDE's settings,
        // is shown as itself rather than as Fill.
        titlebarActions = titlebarBase.some(a => a.key === dbl) ? titlebarBase
            : titlebarBase.concat([{ key: dbl, name: kwinTitlebarNames[dbl] || dbl }]);
        titlebarBox.currentIndex = titlebarActions.findIndex(a => a.key === dbl);
        loading = false;
    }
    Component.onCompleted: reload()
    readonly property var titlebarBase: [{ key: "Maximize", name: i18n("Fill") }, { key: "Minimize", name: i18n("Minimize") },
                                         { key: "Nothing", name: i18n("Do Nothing") }]
    readonly property var kwinTitlebarNames: ({
        "Maximize (vertical only)": i18n("Fill Vertically"), "Maximize (horizontal only)": i18n("Fill Horizontally"),
        "Shade": i18n("Shade"), "Close": i18n("Close"), "Lower": i18n("Lower"), "OnAllDesktops": i18n("Show on All Desktops") })
    property var titlebarActions: titlebarBase

    function setMinimizeEffect(genie) {
        if (loading) return;
        const on = genie ? genieId : "squash";
        const off = genie ? ["squash", "magiclamp"] : [genieId, "magiclamp"];
        for (const e of off) {
            if (e === on) continue;
            host.writeConfig("kwinrc", "Plugins", e + "Enabled", "false");
            if (host.kwinEffectLoaded(e)) host.kwinUnloadEffect(e);
        }
        host.writeConfig("kwinrc", "Plugins", on + "Enabled", "true");
        host.kwinLoadEffect(on);
    }

    SettingsGroup {
        title: i18n("Dock")
        // macOS 26: Size and Magnification side by side, the name above each.
        SliderPairRow {
            SliderCell {
                label: i18n("Size")
                leftText: i18n("Small"); rightText: i18n("Large")
                MacSliderBar {
                    id: sizeSlider
                    from: 16; to: 128; stepSize: 1
                    // Live, like macOS: the Dock follows the slider.
                    onMoved: page.setDockValue("IconSize", Math.round(value))
                }
            }
            SliderCell {
                label: i18n("Magnification")
                // The slider's left end turns magnification off, as on macOS.
                leftText: i18n("Off"); leftText2: i18n("Small"); rightText: i18n("Large")
                MacSliderBar {
                    id: magnifySlider
                    from: 1; to: 2.6; stepSize: 0.05
                    onMoved: page.setDockValue("Magnification", value < 1.05 ? "1" : value.toFixed(2))
                }
            }
        }
    }
    SettingsGroup {
        SettingsRow {
            label: i18n("Minimized window animation")
            MacComboBox {
                id: minimizeBox
                model: [i18n("Genie Effect"), i18n("Scale Effect")]
                onActivated: page.setMinimizeEffect(currentIndex === 0)
            }
        }
        SettingsRow {
            label: i18n("Window title bar double-click action")
            separator: false
            MacComboBox {
                id: titlebarBox
                model: page.titlebarActions.map(a => a.name)
                onActivated: {
                    if (page.loading) return;
                    page.host.writeConfig("kwinrc", "Windows", "TitlebarDoubleClickCommand",
                                          page.titlebarActions[currentIndex].key);
                    page.host.kwinReconfigure();
                }
            }
        }
    }
    SettingsGroup {
        SettingsRow {
            label: i18n("Automatically hide and show the Dock")
            MacSwitch {
                id: autohideSwitch
                onToggled: page.setDockValue("Autohide", checked)
            }
        }
        SettingsRow {
            label: i18n("Animate opening applications")
            MacSwitch {
                id: animateSwitch
                onToggled: page.setDockValue("AnimateLaunch", checked)
            }
        }
        SettingsRow {
            label: i18n("Show indicators for open applications")
            separator: false
            MacSwitch {
                id: indicatorSwitch
                onToggled: page.setDockValue("Indicators", checked)
            }
        }
    }

    SettingsGroup {
        title: i18n("Windows")
        SettingsRow {
            label: i18n("Hot Corners")
            description: i18n("Choose what happens when the pointer moves into a screen corner.")
            separator: false
            QQC2.Button {
                text: i18n("Hot Corners…")
                onClicked: page.host.openExternal("kcm_kwinscreenedges")
            }
        }
    }
}
