// SPDX-License-Identifier: GPL-3.0-or-later
// The one running Finder: it owns the desktop and opens every Finder
// window (from the Dock, "Show in folder", the menu bar or a new launch).
import QtQuick

QtObject {
    id: app
    property Component windowComponent: Component { Main {} }
    property var desktop: Desktop {}
    // Windows made at run time (Finder, Get Info), held until they close.
    property var held: []
    function keep(window) {
        held = held.concat([window]);
        window.closing.connect(() => { held = held.filter(w => w !== window); });
    }
    property var progress: ProgressWindow {}

    function open(url, settings) {
        // The disk's top level opens as macOS's Macintosh HD.
        if (String(url) === "file:///") url = host.macintoshHD();
        const properties = url && String(url) !== "" ? { startUrl: url } : {};
        const window = windowComponent.createObject(null, properties);
        // Keep every open window referenced: unowned objects are otherwise
        // collected (and closed) by the JavaScript garbage collector.
        keep(window);
        if (settings) Qt.callLater(() => window.perform("settings"));
        window.requestActivate();
    }

    property Connections fromBus: Connections {
        target: finderBus
        function onOpenRequested(url, settings) { app.open(url, settings); }
        // Quitting (Quit over D-Bus, or SIGTERM): the desktop fades out first.
        function onQuitRequested() {
            app.held.forEach(w => w.close());
            app.desktop.fadeOut(() => Qt.quit());
        }
    }
    // LocalDrop: a request coming in brings the LocalDrop pane forward (a window
    // already showing it, or one tab that switches to it, or a new window).
    property Connections fromLocalDrop: Connections {
        target: localDrop
        function onShowRequested() {
            const open = app.held.filter(w => w.atLocalDrop !== undefined);
            const showing = open.find(w => w.atLocalDrop);
            if (showing) { showing.raise(); showing.requestActivate(); return; }
            app.open("localdrop:", false);
        }
    }
    property Connections fromHost: Connections {
        target: host
        function onWindowRequested(url) { app.open(url, false); }
    }
}
