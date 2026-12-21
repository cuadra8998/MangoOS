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
    layer.enabled: isFolder
    // "Icon, widget & folder colour" (System Settings > Appearance); empty
    // means the accent colour.
    property string folderColour: String(host.appearance("FolderColour", ""))
    Connections { target: host; function onSettingsChanged() { root.folderColour = String(host.appearance("FolderColour", "")); } }
    layer.effect: MultiEffect {
        colorization: 0.7
        colorizationColor: root.folderColour !== "" ? root.folderColour : Kirigami.Theme.highlightColor
        brightness: 0.18
        saturation: 0.05
    }
    // Only types that have previews: pictures, videos, PDFs and documents.
    property string mimeType
    readonly property bool previewable: /^(image|video)\//.test(mimeType)
        || /pdf|postscript|opendocument|officedocument|epub|comicbook/.test(mimeType)
    Image {
        id: thumb
        anchors.fill: parent
        visible: root.preview && root.previewable && status === Image.Ready
        // Large pictures come straight from the file, sharp at any size;
        // everything else uses KIO's (cached) previews.
        readonly property bool direct: root.width > 200 && /^image\/(png|jpeg|webp|gif|bmp)/.test(root.mimeType)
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
        visible: root.glyph !== ""
        anchors.horizontalCenter: parent.horizontalCenter
        y: parent.height * 0.42
        width: parent.width * 0.34
        height: width
        source: root.glyph
        isMask: true
        color: "#1d5f9e"
        opacity: 0.55
    }
}
