// SPDX-License-Identifier: GPL-3.0-or-later
// MangoOS: Notification Center as on macOS 26: notifications, then widgets
// (Calendar, Batteries), each its own glass card on the right edge. (Tahoe's
// version is the notification list only.)
import QtQuick
import QtQuick.Layouts
import org.kde.kirigami as Kirigami
import "."
import org.kde.plasma.plasmoid
import org.kde.plasma.core as PlasmaCore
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
        // Notification history and banners share the popup material.
        title: "mttkde-notifications"
        takeFocus: true
        width: 364; height: column.height + 20
        property bool hadFocus: false
        onActiveChanged: {
            if (active) hadFocus = true;
            else if (hadFocus) dismiss();
        }
        // Slides in from the right edge and back out, as on macOS (the cards
        // and their glass; the window itself stays put).
        property real slide: width
        NumberAnimation { id: slideIn; target: popup; property: "slide"; to: 0; duration: 320; easing.type: Easing.OutCubic }
        NumberAnimation {
            id: slideOut; target: popup; property: "slide"; to: popup.width; duration: 220; easing.type: Easing.InCubic
            onFinished: center.active = false
        }
        function dismiss() { if (!slideOut.running) { slideIn.stop(); slideOut.start(); } }
        onWidthChanged: root.place(popup)
        Component.onCompleted: {
            root.place(popup);
            visible = true;
            NotificationPopups.markSeen(); requestActivate(); history.forceActiveFocus();
            slideIn.start();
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
                x: 10 + popup.slide; y: 10; width: 344
                spacing: 12
                Controls.NotificationsView {
                    id: history
                    width: parent.width; height: implicitHeight
                    standalone: true
                    backdropColor: popup.backdropColor
                    focus: true
                    Keys.onEscapePressed: popup.dismiss()
                }
                // Widgets, two small ones side by side (macOS's small size).
                Row {
                    id: widgets
                    spacing: 12
                    readonly property int small: (column.width - spacing) / 2
                    WidgetCalendar { id: calendarWidget; width: widgets.small; height: widgets.small }
                    WidgetBatteries { id: batteriesWidget; width: widgets.small; height: widgets.small }
                }
            }
        }
        }
    }
}
