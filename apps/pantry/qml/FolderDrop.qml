// SPDX-License-Identifier: GPL-3.0-or-later
// A place that takes dropped files: a folder, the window's folder, or a
// sidebar location. Ctrl while dropping copies instead of moving.
import QtQuick

DropArea {
    id: drop
    property url target
    keys: ["text/uri-list"]
    onDropped: event => {
        if (!event.hasUrls) return;
        host.drop(event.urls, drop.target, event.proposedAction === Qt.CopyAction);
        event.acceptProposedAction();
    }
}
