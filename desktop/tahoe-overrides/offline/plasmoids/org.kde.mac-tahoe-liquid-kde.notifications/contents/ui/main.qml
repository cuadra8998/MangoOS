// SPDX-License-Identifier: GPL-3.0-or-later
// MangoOS: Notification Center as on macOS 26: notifications, then widgets
// (Calendar, Batteries), each its own glass card on the right edge. (Tahoe's
// version is the notification list only.)
import QtQuick
import QtQuick.Layouts
import QtQuick.Controls as QQC
import org.kde.kirigami as Kirigami
import "."
import org.kde.plasma.plasmoid
import org.kde.plasma.core as PlasmaCore
import org.kde.plasma.workspace.dbus as DBus
import org.kde.mac.tahoe.launcher as Native
import "../../../org.kde.mac-tahoe-liquid-kde.controlcenter/contents/ui" as Controls
PlasmoidItem {
    id: root
    Controls.SettingsEntry { id: settingsEntry; widgetId: Plasmoid.id }
    Plasmoid.hasConfigurationInterface: !settingsEntry.available
    Plasmoid.contextualActions: [settingsEntry]
    readonly property color notificationTextColor: Kirigami.Theme.textColor
    readonly property color notificationBackgroundColor: Kirigami.Theme.backgroundColor
    readonly property color notificationDisabledColor: Kirigami.Theme.disabledTextColor
    readonly property bool historyVisible: center.active
    Component.onCompleted: NotificationPopups.adopt(root)
    Component.onDestruction: NotificationPopups.forget(root)
    Plasmoid.backgroundHints: PlasmaCore.Types.NoBackground
    preferredRepresentation: fullRepresentation
    compactRepresentation: null
    // No bell in the menu bar, as on macOS: Notification Center opens from the
    // date and time (PanelCalendar), the widget's shortcut or a gesture. The
    // widget stays on the panel, invisible, for the banners and the panel.
    fullRepresentation: Item {
        Layout.preferredWidth: 0; Layout.minimumWidth: 0; Layout.maximumWidth: 0
        Layout.preferredHeight: 0; Layout.maximumHeight: 0
        implicitWidth: 0; implicitHeight: 0
    }
    Connections { target: Plasmoid; function onActivated() { root.toggle(); } }
    // The trackpad's two-finger swipes (mangoos-edge-swipe) write a new value
    // here: "open" (in from the right edge), "close" (to the right while it's
    // open) or "toggle", then a time.
    Connections {
        target: Plasmoid.configuration
        function onOpenRequestChanged() {
            // Once Plasma has read the rest of its settings again.
            Qt.callLater(root.request, String(Plasmoid.configuration.openRequest).split(":")[0]);
        }
    }
    function request(what) {
        if (what === "open" && !center.item) center.active = true;
        else if (what === "close" && center.item) center.item.dismiss();
        else if (what === "toggle") root.toggle();
    }
    // A new window each time it opens, already in place: a window shown again
    // reaches KWin before its position does, and KWin's Sliding Notifications
    // then flies it over from the left edge.
    function toggle() { if (center.item) center.item.dismiss(); else center.active = true; }
    function place(window) {
        const screen = root.plasmoid.containment.screenGeometry;
        const available = root.plasmoid.containment.availableScreenRect;
        window.x = screen.x + available.x + available.width - window.width - 6;
        window.y = screen.y + available.y + 6;
    }
    Loader {
        id: center
        active: false
        sourceComponent: Native.NotificationBanner {
        id: popup
        // Notification history and banners share the popup material. Its own
        // title lets KWin slide it in (mangoos-open) and not the banners.
        title: "mttkde-notification-center"
        takeFocus: true
        width: 364; height: column.height + 20
        property bool hadFocus: false
        onActiveChanged: {
            if (active) hadFocus = true;
            else if (hadFocus) dismiss();
        }
        // It slides in from the right edge and back out, as on macOS: KWin
        // moves the finished window, glass and all (mangoos-open), so nothing
        // here is laid out again while it moves.
        function dismiss() { center.active = false; }
        // MangoOS: one menu bar panel open at a time, as on macOS. Opening
        // Notification Center closes Wi-Fi, Battery, Control Center or the
        // calendar, and opening one of those closes it (Tahoe's
        // claimPanelPopup hides the panel open before; it's gone for good).
        onVisibleChanged: if (!visible) dismiss()
        onWidthChanged: root.place(popup)
        Component.onCompleted: {
            root.place(popup);
            glass.claimPanelPopup();
            visible = true;
            NotificationPopups.markSeen(); requestActivate(); history.forceActiveFocus();
        }
        property Native.PopupBackdrop inkBackdrop: Native.PopupBackdrop { window: popup }
        property Native.GlassSettings inkSettings: Native.GlassSettings { component: "notifications" }
        function foregroundFor(item, base) {
            if (!inkSettings.dynamicTinting) return base;
            let tile = item;
            while (tile && tile.fillColor === undefined) tile = tile.parent;
            return Native.AdaptiveContrast.resolve(inkBackdrop, item, base, tile?.fillColor ?? "transparent",
                "notifications.card", tile, inkBackdrop.window?.contentItem, item.Kirigami.Theme.textColor);
        }
        property Native.ControlGlass glass: Native.ControlGlass {
            window: popup
            maskWindow: false
            // Glass under every card.
            surfaces: history.surfaces.map(area => ({x:area.x+column.x,y:area.y+column.y,width:area.width,height:area.height,radius:area.radius,glass:area.glass !== false}))
                .concat([calendarWidget, batteriesWidget].map(card => ({
                    x: column.x + widgets.x + card.x, y: column.y + widgets.y + card.y,
                    width: card.width, height: card.height, radius: card.cornerRadius, fill: card.fillColor, glass: true})))
                .concat([{x: column.x + editWidgets.x, y: column.y + editWidgets.parent.y + editWidgets.y,
                    width: editWidgets.width, height: editWidgets.height, radius: editWidgets.height / 2, glass: true}])
        }
        mainItem: Item {
            id: tile
            width: popup.width; height: popup.height
            Kirigami.Theme.inherit: false
            Kirigami.Theme.textColor: root.notificationTextColor
            Kirigami.Theme.backgroundColor: root.notificationBackgroundColor
            Kirigami.Theme.disabledTextColor: root.notificationDisabledColor
            Column {
                id: column
                x: 10; y: 10; width: 344
                // macOS: 16 between the last notification and the widgets (the
                // list keeps 6 below its last card).
                spacing: 10
                Controls.NotificationsView {
                    id: history
                    width: parent.width; height: implicitHeight
                    standalone: true
                    backdropColor: popup.backdropColor
                    focus: true
                    Keys.onEscapePressed: popup.dismiss()
                }
                // Widgets, two small ones side by side (macOS's small size:
                // 164 with 16 between, measured on macOS 26).
                Row {
                    id: widgets
                    spacing: 16
                    readonly property int small: (column.width - spacing) / 2
                    WidgetCalendar { id: calendarWidget; width: widgets.small; height: widgets.small }
                    WidgetBatteries { id: batteriesWidget; width: widgets.small; height: widgets.small }
                }
                // macOS's Edit Widgets pill, centred 16 below the widgets: it
                // opens the widget gallery (Plasma's).
                Item {
                    width: column.width; height: editWidgets.height + 6
                QQC.AbstractButton {
                    id: editWidgets
                    x: (parent.width - width) / 2; y: 6
                    width: editLabel.implicitWidth + 18; height: 23
                    Accessible.name: editLabel.text
                    onClicked: {
                        DBus.SessionBus.asyncCall({service: "org.kde.plasmashell", path: "/PlasmaShell",
                            iface: "org.kde.PlasmaShell", member: "toggleWidgetExplorer"});
                        popup.dismiss();
                    }
                    contentItem: Item {}
                    background: Rectangle {
                        radius: height / 2
                        color: Kirigami.Theme.textColor
                        opacity: editWidgets.down ? 0.14 : editWidgets.hovered ? 0.08 : 0
                    }
                    Text {
                        id: editLabel
                        anchors.centerIn: parent
                        text: i18n("Edit Widgets")
                        color: popup.foregroundFor(editLabel, Kirigami.Theme.textColor)
                        opacity: 0.7
                        font.family: "SF Pro Text"; font.pixelSize: 11; font.weight: Font.Medium
                    }
                }
                }
            }
        }
        }
    }
}
