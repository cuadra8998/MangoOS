// SPDX-License-Identifier: GPL-3.0-or-later
// General > Storage, as on macOS Tahoe: the disk's name and how much is
// used, one coloured bar split by category with a legend, then the
// categories with their sizes. Sizes are measured in the background.
import QtQuick
import QtQuick.Controls as QQC2
import QtQuick.Layouts
import org.kde.kirigami as Kirigami

SettingsPage {
    id: page
    title: i18n("Storage")

    property real total: 0
    property real used: 0
    property bool measured: false
    // name, colour, size (bytes), paths
    property var categories: [
        { key: "apps", name: i18n("Applications"), color: "#ff3b30", paths: ["/var/lib/flatpak", "~/.local/share/flatpak"] },
        { key: "games", name: i18n("Games"), color: "#af52de", paths: ["~/.local/share/Steam/steamapps", "~/Games", "~/.var/app/com.valvesoftware.Steam/.local/share/Steam/steamapps"] },
        { key: "docs", name: i18n("Documents"), color: "#ff9f0a", paths: ["~/Documents", "~/Downloads", "~/Desktop", "~/Pictures", "~/Music", "~/Videos"] },
        { key: "trash", name: i18n("Trash"), color: "#a2845e", paths: ["~/.local/share/Trash"] },
    ]
    property var sizes: ({})
    readonly property real known: Object.keys(sizes).reduce((sum, k) => sum + sizes[k], 0)
    // Everything else on the disk: MangoOS itself, caches, settings, logs.
    readonly property real systemData: Math.max(0, used - known)

    function bytes(n) {
        if (n <= 0) return i18n("Zero KB");
        const units = ["bytes", "KB", "MB", "GB", "TB"];
        let i = 0;
        while (n >= 1000 && i < units.length - 1) { n /= 1000; ++i; }
        return (i === 0 ? n : n.toFixed(n < 10 ? 2 : n < 100 ? 1 : 0)) + " " + units[i];
    }

    function measure() {
        // Capacity and use of the disk holding the home folders (macOS units).
        host.runAsync("df", ["-B1", "--output=size,used", host.runText("sh", ["-c", "echo $HOME"])], (code, out) => {
            const f = out.split("\n").pop().trim().split(/\s+/);
            page.total = Number(f[0]) || 0;
            page.used = Number(f[1]) || 0;
        });
        const home = host.runText("sh", ["-c", "echo $HOME"]);
        let pending = page.categories.length;
        const result = {};
        for (const c of page.categories) {
            const paths = c.paths.map(p => p.replace(/^~/, home));
            // du reports each path; missing ones just print an error.
            host.runAsync("sh", ["-c", "du -sb \"$@\" 2>/dev/null | awk '{s+=$1} END {print s+0}'", "du", ...paths], (code, out) => {
                result[c.key] = Number(out) || 0;
                if (--pending === 0) {
                    page.sizes = result;
                    page.measured = true;
                }
            }, 300000);
        }
    }
    Component.onCompleted: measure()

    // ---- The disk ------------------------------------------------------------------------
    SettingsGroup {
        Layout.topMargin: 10
        Item {
            Layout.fillWidth: true
            implicitHeight: diskColumn.implicitHeight + 28
            ColumnLayout {
                id: diskColumn
                anchors.left: parent.left; anchors.right: parent.right
                anchors.margins: 14
                anchors.verticalCenter: parent.verticalCenter
                spacing: 10
                RowLayout {
                    spacing: 10
                    Kirigami.Icon { implicitWidth: 36; implicitHeight: 36; source: "drive-harddisk" }
                    ColumnLayout {
                        spacing: 0
                        QQC2.Label { text: i18n("Mango HD"); font.weight: Font.DemiBold }
                        QQC2.Label {
                            opacity: 0.6
                            text: page.total ? i18n("%1 of %2 used", page.bytes(page.used), page.bytes(page.total)) : i18n("Calculating…")
                        }
                    }
                }
                // One bar, coloured by category, grey for system data, empty for free.
                Rectangle {
                    Layout.fillWidth: true
                    implicitHeight: 20
                    radius: 5
                    color: Qt.rgba(0.5, 0.5, 0.5, 0.18)
                    clip: true
                    Row {
                        id: bar
                        anchors.fill: parent
                        Repeater {
                            model: page.measured ? page.categories : []
                            delegate: Rectangle {
                                required property var modelData
                                height: bar.height
                                width: page.total ? bar.width * (page.sizes[modelData.key] || 0) / page.total : 0
                                color: modelData.color
                            }
                        }
                        Rectangle {
                            height: bar.height
                            width: page.total ? bar.width * (page.measured ? page.systemData : page.used) / page.total : 0
                            color: "#8e8e93"
                            Behavior on width { NumberAnimation { duration: 250 } }
                        }
                    }
                }
                Flow {
                    Layout.fillWidth: true
                    spacing: 14
                    Repeater {
                        model: page.measured ? page.categories.concat([{ name: i18n("System Data"), color: "#8e8e93" }]) : []
                        delegate: Row {
                            required property var modelData
                            spacing: 5
                            Rectangle { width: 9; height: 9; radius: 4.5; color: modelData.color; anchors.verticalCenter: parent.verticalCenter }
                            QQC2.Label { text: modelData.name; font.pointSize: Kirigami.Theme.smallFont.pointSize; opacity: 0.75 }
                        }
                    }
                }
            }
        }
    }

    // ---- Categories ------------------------------------------------------------------------
    SettingsGroup {
        Repeater {
            model: page.categories
            delegate: SettingsRow {
                required property var modelData
                required property int index
                label: modelData.name
                QQC2.Label {
                    text: page.measured ? page.bytes(page.sizes[modelData.key] || 0) : i18n("Calculating…")
                    opacity: 0.6
                }
            }
        }
        SettingsRow {
            label: i18n("System Data")
            description: i18n("MangoOS itself, caches, settings and logs")
            separator: false
            QQC2.Label { text: page.measured ? page.bytes(page.systemData) : i18n("Calculating…"); opacity: 0.6 }
        }
    }

    // ---- Recommendations --------------------------------------------------------------------
    SettingsGroup {
        title: i18n("Recommendations")
        SettingsRow {
            label: i18n("Empty Trash")
            description: page.measured ? i18n("Items in the Trash use %1.", page.bytes(page.sizes.trash || 0)) : ""
            separator: false
            QQC2.Button {
                text: i18n("Empty Trash…")
                enabled: page.measured && (page.sizes.trash || 0) > 0
                onClicked: emptyDialog.open()
            }
        }
    }
    Kirigami.PromptDialog {
        id: emptyDialog
        title: i18n("Empty the Trash?")
        subtitle: i18n("The items in the Trash will be deleted permanently. You can't undo this.")
        standardButtons: Kirigami.Dialog.Cancel
        customFooterActions: [
            Kirigami.Action {
                text: i18n("Empty Trash")
                onTriggered: {
                    emptyDialog.close();
                    host.runAsync("gio", ["trash", "--empty"], () => page.measure());
                }
            }
        ]
    }
}
