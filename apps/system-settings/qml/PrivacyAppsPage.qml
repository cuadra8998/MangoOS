// SPDX-License-Identifier: GPL-3.0-or-later
// One kind of access in Privacy & Security (Location Services, Camera...):
// the apps that have it or asked for it, each with a switch. Files &
// Folders lists each app's folders, as on macOS.
import QtQuick
import QtQuick.Controls as QQC2
import QtQuick.Layouts
import org.kde.kirigami as Kirigami

SettingsPage {
    id: page
    property string category
    property string categoryTitle
    property string categoryIcon
    property color categoryTint: "#8e8e93"
    title: categoryTitle

    FlatpakPermissions { id: perms; host: page.host }
    Component.onCompleted: perms.load()
    readonly property var shown: perms.loaded ? perms.appsFor(category) : []

    readonly property var blurbs: ({
        "location": i18n("Allow the apps below to determine your approximate location."),
        "bluetooth": i18n("Allow the apps below to connect to Bluetooth devices."),
        "camera": i18n("Allow the apps below to access your camera. Turning it off for a game or browser keeps its graphics and controllers."),
        "files": i18n("Allow the apps below to access files and folders."),
        "fulldisk": i18n("Allow the apps below to access all of your files, including other apps' data."),
    })

    // ---- Heading ---------------------------------------------------------------------------------
    SettingsGroup {
        Item {
            Layout.fillWidth: true
            implicitHeight: head.implicitHeight + 24
            RowLayout {
                id: head
                anchors.left: parent.left; anchors.right: parent.right
                anchors.margins: 12
                anchors.verticalCenter: parent.verticalCenter
                spacing: 12
                Rectangle {
                    implicitWidth: 30; implicitHeight: 30; radius: 7
                    color: page.categoryTint
                    Kirigami.Icon { anchors.centerIn: parent; width: 18; height: 18; source: page.categoryIcon; isMask: true; color: "white" }
                }
                ColumnLayout {
                    Layout.fillWidth: true
                    spacing: 2
                    QQC2.Label { text: page.categoryTitle; font.weight: Font.DemiBold }
                    QQC2.Label {
                        Layout.fillWidth: true
                        wrapMode: Text.Wrap
                        opacity: 0.6
                        font.pointSize: Kirigami.Theme.smallFont.pointSize
                        text: (page.blurbs[page.category] || "") + " " + i18n("Changes take effect the next time the app opens.")
                    }
                }
            }
        }
    }

    // ---- Apps ------------------------------------------------------------------------------------
    SettingsGroup {
        visible: perms.loaded
        Repeater {
            model: page.shown
            delegate: ColumnLayout {
                id: appItem
                required property var modelData
                required property int index
                Layout.fillWidth: true
                spacing: 0
                property bool expanded: false
                readonly property bool lastRow: index === page.shown.length - 1
                readonly property bool fullDisk: perms.fullDisk(modelData)

                // The app: icon, name, and its switch (or, for files, a disclosure arrow).
                QQC2.ItemDelegate {
                    id: appRow
                    Layout.fillWidth: true
                    implicitHeight: 44
                    leftPadding: 12; rightPadding: 12
                    hoverEnabled: page.category === "files"
                    onClicked: if (page.category === "files") appItem.expanded = !appItem.expanded
                    background: Rectangle {
                        color: Kirigami.Theme.textColor
                        opacity: appRow.down && page.category === "files" ? 0.10 : appRow.hovered ? 0.05 : 0
                        Rectangle {
                            visible: !appItem.lastRow || appItem.expanded
                            anchors.bottom: parent.bottom
                            anchors.left: parent.left; anchors.leftMargin: 48
                            anchors.right: parent.right; anchors.rightMargin: 12
                            height: 1
                            color: Qt.rgba(0.5, 0.5, 0.5, 0.18)
                        }
                    }
                    contentItem: RowLayout {
                        spacing: 12
                        Kirigami.Icon {
                            visible: page.category === "files"
                            implicitWidth: 12; implicitHeight: 12
                            source: appItem.expanded ? "go-down-symbolic" : "go-next-symbolic"
                            opacity: 0.55
                        }
                        Kirigami.Icon { implicitWidth: 24; implicitHeight: 24; source: appItem.modelData.icon }
                        ColumnLayout {
                            Layout.fillWidth: true
                            spacing: 0
                            QQC2.Label { text: appItem.modelData.name; Layout.fillWidth: true; elide: Text.ElideRight }
                            QQC2.Label {
                                visible: page.category === "files"
                                text: appItem.fullDisk ? i18n("Has Full Disk Access")
                                    : i18np("%1 folder", "%1 folders", perms.folders.filter(f => perms.hasFs(appItem.modelData, f.key)).length)
                                opacity: 0.55
                                font.pointSize: Kirigami.Theme.smallFont.pointSize
                            }
                        }
                        MacSwitch {
                            visible: page.category !== "files"
                            checked: perms.allowed(page.category, appItem.modelData)
                            onToggled: perms.setAllowed(page.category, appItem.modelData, checked)
                        }
                    }
                }

                // Files & Folders: each folder the app can reach, with its own switch.
                Repeater {
                    model: appItem.expanded ? perms.folders.filter(f => perms.hasFs(appItem.modelData, f.key)
                                                                    || appItem.modelData.denied["filesystems:" + f.key]) : []
                    delegate: SettingsRow {
                        required property var modelData
                        required property int index
                        Layout.leftMargin: 60
                        label: modelData.name
                        separator: !(appItem.lastRow && index === perms.folders.filter(f => perms.hasFs(appItem.modelData, f.key)
                                                                    || appItem.modelData.denied["filesystems:" + f.key]).length - 1)
                        MacSwitch {
                            enabled: !appItem.fullDisk
                            checked: appItem.fullDisk || perms.hasFs(appItem.modelData, modelData.key)
                            onToggled: perms.setFolder(appItem.modelData, modelData.key, checked)
                        }
                    }
                }
            }
        }
        // Nothing has asked yet.
        QQC2.Label {
            visible: page.shown.length === 0
            Layout.fillWidth: true
            Layout.margins: 16
            horizontalAlignment: Text.AlignHCenter
            opacity: 0.55
            text: i18n("No Items")
        }
    }
    QQC2.BusyIndicator { visible: !perms.loaded; running: visible; Layout.alignment: Qt.AlignHCenter }
}
