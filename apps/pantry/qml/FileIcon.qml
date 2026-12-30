// SPDX-License-Identifier: GPL-3.0-or-later
// A file's picture: its preview when there is one (images, videos, PDFs),
// otherwise its type icon.
import QtQuick
import QtQuick.Effects
import org.kde.kirigami as Kirigami

Item {
    id: root
    property url url
    property string iconName
    property bool preview: true
    // An engraved symbol on special folders (Applications, System, Users).
    property string glyph
    // macOS 26 tints folders with the accent colour.
    readonly property bool isFolder: /^(folder|inode-directory|user-(home|desktop|trash-full)|user-)/.test(iconName) && !/trash/.test(iconName)
    // "Icon, widget & folder colour" (System Settings > Appearance); empty
    // means the accent colour.
    property string folderColour: String(host.appearance("FolderColour", ""))
    Connections { target: host; function onSettingsChanged() { root.folderColour = String(host.appearance("FolderColour", "")); } }
    // Customize Folder (macOS 26): a colour tag colours the folder, or a
    // custom colour; an emoji or a symbol sits on its face.
    property var look: ({})
    property var tagList: []
    // TagDots' colours (macOS's tag colours).
    readonly property var tagSwatches: ({
        "Red": "#ff453a", "Orange": "#ff9f0a", "Yellow": "#ffd60a", "Green": "#32d74b",
        "Blue": "#0a84ff", "Purple": "#bf5af2", "Gray": "#98989d",
    })
    function reloadLook() {
        const local = isFolder && String(url).startsWith("file:");
        look = local ? folderLooks.look(url) : ({});
        tagList = local ? host.tags(url) : [];
    }
    onUrlChanged: reloadLook()
    onIsFolderChanged: reloadLook()
    Component.onCompleted: reloadLook()
    Connections {
        target: host
        function onTagsChanged() { root.reloadLook(); }
    }
    Connections {
        target: folderLooks
        function onChanged() { root.reloadLook(); }
    }
    readonly property string tagColour: {
        for (const tag of tagList)
            if (tagSwatches[tag] !== undefined) return tagSwatches[tag];
        return "";
    }
    readonly property color tint: tagColour !== "" ? tagColour
        : look.custom ? look.custom
        : folderColour !== "" ? folderColour : Kirigami.Theme.highlightColor
    readonly property string emoji: isFolder && look.emoji ? look.emoji : ""
    readonly property string symbol: isFolder && look.symbol ? look.symbol : ""
    // Only types that have previews: pictures, videos, PDFs and documents.
    property string mimeType
    readonly property bool previewable: /^(image|video)\//.test(mimeType)
        || /pdf|postscript|opendocument|officedocument|epub|comicbook/.test(mimeType)
    // The picture, tinted when it is a folder (the symbol too, engraved in the
    // folder's colour); an emoji keeps its own colours, on top.
    Item {
        id: body
        anchors.fill: parent
        layer.enabled: root.isFolder
        layer.effect: MultiEffect {
            // A colour chosen for the folder covers it fully (macOS's bright
            // tag colours); the accent tint is softer.
            colorization: root.tagColour !== "" || root.look.custom ? 1 : 0.7
            colorizationColor: root.tint
            brightness: 0.18
            saturation: 0.05
        }
    Image {
        id: thumb
        anchors.fill: parent
        visible: root.preview && root.previewable && status === Image.Ready
        // Large pictures come straight from the file, sharp at any size;
        // everything else uses KIO's (cached) previews.
        // (Only files on disk: Qt can't read the Trash's trash:/ addresses.)
        readonly property bool direct: root.width > 200 && /^image\/(png|jpeg|webp|gif|bmp)/.test(root.mimeType)
            && String(root.url).startsWith("file:")
        source: !(root.preview && root.previewable && root.width >= 32) ? ""
            : direct ? root.url : "image://thumb/" + root.url
        sourceSize: direct ? Qt.size(root.width * 2, root.height * 2) : Qt.size(256, 256)
        asynchronous: true
        cache: true
        fillMode: Image.PreserveAspectFit
        smooth: true
    }
    Kirigami.Icon {
        anchors.fill: parent
        visible: !thumb.visible
        source: root.iconName || "text-x-generic"
    }
    Kirigami.Icon {
        visible: (root.symbol !== "" || root.glyph !== "") && root.emoji === ""
        anchors.horizontalCenter: parent.horizontalCenter
        y: parent.height * 0.42
        width: parent.width * 0.34
        height: width
        source: root.symbol !== "" ? root.symbol + "-symbolic" : root.glyph
        isMask: true
        color: "#1d5f9e"
        opacity: 0.55
    }
    }
    Text {
        visible: root.emoji !== "" && root.width >= 16
        anchors.horizontalCenter: parent.horizontalCenter
        // Centred on the folder's front, a little over a third of its width.
        y: parent.height * 0.6 - height / 2
        text: root.emoji
        font.family: "Noto Color Emoji"
        font.pixelSize: Math.max(6, parent.width * 0.36)
        renderType: Text.QtRendering
    }
}
