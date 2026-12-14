import QtQuick
import org.kde.mac.tahoe.launcher as NativeGlass
import QtQml
import org.kde.plasma.core as PlasmaCore
import org.kde.plasma.components as PlasmaComponents
import org.kde.plasma.plasmoid
import org.kde.kirigami as Kirigami

PlasmaCore.Dialog {
	id: root
	title: "mttkde-apps"
	property bool floatingSearch: false
	property Item dockAnchor
	readonly property NativeGlass.GlassSettings glassSettings: NativeGlass.GlassSettings {
		component: "apps"
		// Spotlight's frameless window must not get the Launchpad frame
		// material: it outlines the whole (invisible) window.
		window: root.spotlight ? null : root
		frameSource: main.goldenGateEdition ? "dialogs/launcher-apps" : ""
	}

	objectName: "popupWindow"
	type: PlasmaCore.Dialog.AppletPopup
	flags: Qt.WindowStaysOnTopHint

	// MangoOS: macOS Tahoe Spotlight. The window has no frame; its glass is a
	// set of animated shapes (capsule + four scope circles) that pinch apart
	// when it opens and flow back into one panel for results.
	readonly property bool spotlight: floatingSearch
	backgroundHints: spotlight ? PlasmaCore.Dialog.NoBackground : PlasmaCore.Dialog.StandardBackground
	readonly property real capsuleHeight: 50
	readonly property real scopeSize: 50
	readonly property real scopeGap: 10
	readonly property real panelRadius: 26
	readonly property var scopes: [
		{ scope: "apps", icon: Qt.resolvedUrl("icons/AppsIcon.svg"), tip: i18n("Apps") },
		{ scope: "files", icon: "folder-symbolic", tip: i18n("Files") },
		{ scope: "actions", icon: Qt.resolvedUrl("icons/ActionsIcon.svg"), tip: i18n("Actions") },
		{ scope: "clipboard", icon: Qt.resolvedUrl("icons/ClipboardIcon.svg"), tip: i18n("Clipboard") },
	]
	// The scope circles overshoot as they bubble out, the last one past the
	// panel's right end: the window keeps this much clear room on the right
	// (no glass there), so the bounce isn't cut off.
	readonly property real bloomRoom: spotlight ? 40 : 0
	readonly property real spotlightWidth: fs.implicitWidth - bloomRoom
	readonly property real capsuleRest: spotlightWidth - scopes.length * (scopeSize + scopeGap)
	// bloom: 0 = one wide capsule, 1 = capsule and separate circles.
	property real bloom: 1
	NumberAnimation on bloom { id: bloomAnimation; running: false; from: 0; to: 1; duration: 720 }
	// morph: 0 = idle capsule, 1 = results panel.
	property real morph: spotlight && main && !main.spotlightIdle ? 1 : 0
	Behavior on morph { NumberAnimation { duration: 380; easing.type: Easing.InOutCubic } }
	readonly property real spotlightReveal: Math.max(0, Math.min(1, (morph - 0.55) / 0.45))

	function clamp01(t) { return Math.max(0, Math.min(1, t)); }
	function outBack(t) { const c1 = 1.9, c3 = c1 + 1; return 1 + c3 * Math.pow(t - 1, 3) + c1 * Math.pow(t - 1, 2); }
	function outCubic(t) { return 1 - Math.pow(1 - t, 3); }
	// Where the capsule's right end sits and how far each circle has emerged.
	readonly property real merge: clamp01(morph / 0.45)
	readonly property real capsuleRight: {
		const bloomed = spotlightWidth + (capsuleRest - spotlightWidth) * outBack(clamp01(bloom / 0.55));
		return bloomed + (spotlightWidth - bloomed) * outCubic(merge);
	}
	function scopeProgress(i) {
		return outBack(clamp01((bloom - 0.2 - i * 0.09) / 0.5)) * (1 - outCubic(merge));
	}
	function scopeRect(i) {
		const t = scopeProgress(i);
		const size = scopeSize * (0.5 + 0.5 * Math.min(1.08, t));
		const home = capsuleRest + scopeGap + i * (scopeSize + scopeGap) + scopeSize / 2;
		const tucked = capsuleRight - size / 2 - 4;
		const cx = tucked + (home - tucked) * t;
		// Swelling past full size grows downward: the window's top is the bar's.
		return Qt.rect(cx - size / 2, Math.max(0, (capsuleHeight - size) / 2), size, size);
	}
	// Glass islands must be exact rounded rectangles, so touching shapes are
	// joined into one stretched capsule - that join is the liquid "pinch".
	readonly property var glassSurfaces: {
		if (!spotlight) return [];
		const grow = outCubic(clamp01((morph - 0.35) / 0.65));
		if (grow > 0) {
			const h = Math.round(capsuleHeight + (fs.implicitHeight - capsuleHeight) * grow);
			const r = capsuleHeight / 2 + (panelRadius - capsuleHeight / 2) * grow;
			return [{ x: 0, y: 0, width: Math.round(spotlightWidth), height: h, radius: Math.min(r, h / 2) }];
		}
		const parts = [Qt.rect(0, 0, capsuleRight, capsuleHeight)];
		for (let i = 0; i < scopes.length; ++i) parts.push(scopeRect(i));
		parts.sort((a, b) => a.x - b.x);
		const joined = [];
		for (const p of parts) {
			const last = joined[joined.length - 1];
			if (last && p.x <= last.x + last.width + 3) {
				const x = Math.min(last.x, p.x), y = Math.min(last.y, p.y);
				const right = Math.max(last.x + last.width, p.x + p.width);
				const bottom = Math.max(last.y + last.height, p.y + p.height);
				joined[joined.length - 1] = Qt.rect(x, y, right - x, bottom - y);
			} else {
				joined.push(p);
			}
		}
		return joined.filter(r => r.width >= 2 && r.height >= 2).map(r => {
			const x = Math.round(r.x), y = Math.round(r.y);
			const w = Math.round(r.x + r.width) - x;
			let h = Math.round(r.y + r.height) - y;
			if (h % 2) h += 1;
			return { x: x, y: y, width: Math.max(w, h), height: h, radius: h / 2 };
		});
	}
	readonly property NativeGlass.ControlGlass spotlightGlass: NativeGlass.ControlGlass {
		window: root.spotlight ? root : null
		surfaces: root.glassSurfaces
	}

	location: Plasmoid.configuration.floating || Plasmoid.configuration.launcherPosition == 2 ? "Floating" : Plasmoid.location
	hideOnWindowDeactivate: false

	function checkDismissal() {
		if (visible) {
			dismissTimer.restart();
		}
	}

	readonly property Timer dismissTimer: Timer {
		// Focus can pass between the app panel, search capsule and options menu.
		interval: 150
		onTriggered: {
			if (root.visible && !main.popupHasFocus && !main.menuOpen) {
				root.visible = false;
			}
		}
	}

	function syncSize() {
		// Dialog writes compositor geometry back into mainItem. Apply the
		// requested size after the preset bindings have settled.
		width = Math.round(fs.implicitWidth + margins.left + margins.right);
		height = Math.round(fs.implicitHeight + margins.top + margins.bottom);
		fs.width = fs.implicitWidth;
		fs.height = fs.implicitHeight;
		reposition();
	}

	function reposition() {
		if (!parent || !main) {
			return;
		}
		if (spotlight) {
			const screen = kicker.screenGeometry;
			// Centre the panel itself, not the clear room on its right.
			x = Math.round(screen.x + screen.width / 2 - margins.left - spotlightWidth / 2);
			y = Math.round(screen.y + screen.height * 0.2);
			return;
		}
		var pos = popupPosition(width, height);
		x = pos.x;
		y = pos.y;
	}

	readonly property int configuredIconSize: {
		switch(Plasmoid.configuration.appsIconSize){
			case 0: return Kirigami.Units.iconSizes.smallMedium;
			case 1: return Kirigami.Units.iconSizes.medium;
			case 2: return Kirigami.Units.iconSizes.large;
			case 3: return Kirigami.Units.iconSizes.huge;
			default: return 64
		}
	}
	readonly property int iconSize: Math.min(cellSizeWidth, Math.round(configuredIconSize * 85 / 64))
	readonly property int columns: Plasmoid.configuration.numberColumns
	// Compress the column pitch when the preferred grid would exceed the available screen.
	readonly property int cellSizeWidth: {
		const pitch = Math.round(configuredIconSize * 140 / 64);
		const available = kicker.screenGeometry.width - gridFramePadding;
		return available > 0 ? Math.min(pitch, Math.floor(available / columns)) : pitch;
	}
	readonly property int gridFramePadding: 48
	readonly property int cellSizeHeight: Math.round(configuredIconSize * 128 / 64)
	property int rows: plasmoid.configuration.numberOfRows
	
	property bool openingSearchFocus: false
	onActiveChanged: {
		if (active && openingSearchFocus) Qt.callLater(main.focusSearch);
	}
	onVisibleChanged: {
		openingSearchFocus = visible;
		if (!visible) {
			main.closeSearchPopup();
			reset();
		} else {
			if (spotlight) {
				bloom = 0;
				bloomAnimation.restart();
			}
			syncSize();
			requestActivate();
			Qt.callLater(main.focusSearch);
		}
	}

	onHeightChanged: {
		reposition();
		if (height !== Math.round(fs.implicitHeight + margins.top + margins.bottom)) Qt.callLater(syncSize);
	}
	onWidthChanged: {
		reposition();
		if (width !== Math.round(fs.implicitWidth + margins.left + margins.right)) Qt.callLater(syncSize);
	}

	function toggle() {
		root.visible = false;
	}

	function reset() {
		main.reset()
	}

	function popupPosition(width, height) {
		const anchor = dockAnchor || parent;
		var searchHeight = main.detachedSearch ? main.searchPopupHeight + main.searchPopupGap : 0;
		height += searchHeight;
		var screenAvail = Plasmoid.availableScreenRect;
		var screen/*Geom*/ = kicker.screenGeometry;
		//QtBug - QTBUG-64115
		/*var screen = Qt.rect(screenAvail.x + screenGeom.x,
				screenAvail.y + screenGeom.y,
				screenAvail.width,
				screenAvail.height);*/

		var offset = 0

		if (Plasmoid.configuration.offsetX > 0 && Plasmoid.configuration.floating) {
			offset = Plasmoid.configuration.offsetX
		} else {
			offset = plasmoid.configuration.floating ? anchor.height * 0.35 : 0
		}
		// Fall back to bottom-left of screen area when the applet is on the desktop or floating.
		var x = offset;
		var y = screen.height - height - offset;
		var horizMidPoint = screen.x + (screen.width / 2);
		var vertMidPoint = screen.y + (screen.height / 2);
		var appletTopLeft = anchor.mapToGlobal(0, 0);
		var appletBottomLeft = anchor.mapToGlobal(0, anchor.height);

		if (Plasmoid.configuration.launcherPosition != 0){
			x = horizMidPoint - width / 2;
		} else {
			x = (appletTopLeft.x < horizMidPoint) ? screen.x : (screen.x + screen.width) - width;
			if (Plasmoid.configuration.floating) {
				if (appletTopLeft.x < horizMidPoint) {
					x += offset
				} else if (appletTopLeft.x + width > horizMidPoint){
					x -= offset
				}
			}
		}

		if (Plasmoid.configuration.launcherPosition != 2){
			if (Plasmoid.location == PlasmaCore.Types.TopEdge) {
				if (Plasmoid.configuration.floating) {
											/*this is floatingAvatar.width*/
					if (Plasmoid.configuration.offsetY > 0) {
						offset = (125 * 1) / 2 + Plasmoid.configuration.offsetY
					} else {
						offset = (125 * 1) / 2 + anchor.height * 0.125
					}
				}
				y = screen.y + anchor.height + panelSvg.margins.bottom + offset;
			} else {
				if (Plasmoid.configuration.offsetY > 0) {
					offset = Plasmoid.configuration.offsetY
				}
				y = screen.y + screen.height - anchor.height - height - panelSvg.margins.top - offset * 2.5;
			}
		} else {
			y = vertMidPoint - height / 2
		}

		return Qt.point(x, y + searchHeight);
	}

	FocusScope {
		id: fs
		focus: true
		// The reference frame is 1028 logical pixels wide at the default seven columns.
		implicitWidth: root.spotlight ? Math.min(880, Math.round(kicker.screenGeometry.width * 0.9)) + root.bloomRoom
				: root.cellSizeWidth * root.columns + root.gridFramePadding - root.margins.left - root.margins.right
		implicitHeight: root.spotlight ? Math.min(620, Math.round(kicker.screenGeometry.height * 0.62))
				: main.inlineSearchHeight + main.categoryHeight + main.gridTopSpacing
				+ root.cellSizeHeight * root.rows + 37 - root.margins.top - root.margins.bottom
		// Let Dialog follow the content size. Equal, changing min/max hints
		// can leave Wayland constrained to the previous preset's configure.
		width: implicitWidth
		height: implicitHeight
		onWidthChanged: if (width !== implicitWidth) Qt.callLater(root.syncSize)
		onHeightChanged: if (height !== implicitHeight) Qt.callLater(root.syncSize)
		onImplicitWidthChanged: Qt.callLater(root.syncSize)
		onImplicitHeightChanged: Qt.callLater(root.syncSize)
		Component.onCompleted: Qt.callLater(root.syncSize)
		
		// We want the MainView to have an uniform margin through different plasma themes
		property real innerPadding: 15

		Item {
			id: mainItem
			x: root.spotlight ? 0 : - dialogSvg.margins.left
			y: root.spotlight ? 0 : - dialogSvg.margins.top
			// Spotlight has no frame: its content is exactly the glass panel
			// (with a frame's margins added it ran past the window's right edge).
			width: root.spotlight ? root.spotlightWidth : parent.width + dialogSvg.margins.left + dialogSvg.margins.right
			height: root.spotlight ? parent.height : parent.height + dialogSvg.margins.top + dialogSvg.margins.bottom

			MainView {
				id: main
				width: mainItem.width - fs.innerPadding
				height: mainItem.height - fs.innerPadding * (main.tahoeStyle ? 1 : 2)
				x: fs.innerPadding
				y: root.spotlight ? 0 : main.tahoeStyle ? 8 : fs.innerPadding
			}

			// Spotlight's scope circles: Apps, Files, Actions, Clipboard.
			Repeater {
				model: root.spotlight ? root.scopes : []
				delegate: Item {
					id: scopeButton
					required property var modelData
					required property int index
					readonly property rect box: root.scopeRect(index)
					readonly property bool active: modelData.scope === "clipboard" ? main.clipboardMode
						: !main.clipboardMode && main.spotlightScope === modelData.scope
					x: box.x; y: box.y; width: box.width; height: box.height
					opacity: root.clamp01(root.scopeProgress(index))
					visible: opacity > 0.01
					Rectangle {
						anchors.fill: parent
						radius: width / 2
						color: scopeButton.active ? Qt.rgba(main.textColor.r, main.textColor.g, main.textColor.b, 0.22)
							: scopeHover.hovered ? Qt.rgba(main.textColor.r, main.textColor.g, main.textColor.b, 0.1) : "transparent"
						Behavior on color { ColorAnimation { duration: 120 } }
					}
					Kirigami.Icon {
						anchors.centerIn: parent
						width: Math.round(parent.width * 0.4)
						height: width
						source: scopeButton.modelData.icon
						isMask: true
						color: main.textColor
					}
					HoverHandler {
						id: scopeHover
						cursorShape: Qt.PointingHandCursor
						onHoveredChanged: main.hoveredScope = hovered ? scopeButton.modelData.scope : ""
					}
					TapHandler { onTapped: main.setSpotlightScope(scopeButton.modelData.scope) }
					Accessible.role: Accessible.Button
					Accessible.name: modelData.tip
				}
			}
		}

		Keys.onPressed: function(event) {
			if (event.key == Qt.Key_Escape) {
				root.visible = false;
			}
		}
	}

	function refreshModel() {
		main.reload()
	}

	Component.onCompleted: {
		kicker.reset.connect(reset);
		rootModel.refresh();
	}
}
