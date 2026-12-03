import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import qs
import qs.modules.components
import qs.modules.services

// Widget canvas, toggled from the bar's grid icon (see Panel.qml). Same
// Config.widgetGridColumns x Config.widgetGridRowCount snap grid as the lock screen's
// LockGrid.qml - each entry in ShellSettings.desktopWidgets carries a col/row/colSpan/rowSpan
// cell rect, dragged and resized directly on this surface.
Item {
    id: root

    IpcHandler {
        target: "desktopwidgets"

        function toggle(): void {
            DesktopWidgetsState.toggle();
        }

        function show(): void {
            DesktopWidgetsState.show();
        }

        function hide(): void {
            DesktopWidgetsState.hide();
        }
    }

    // Mapped once, for the shell's lifetime (see MaskedLayershell) - never unmapped on
    // open/close, which is the fix for quickshell's intermittent segfault in
    // QWaylandWindow::calculateScreenFromSurfaceEvents (map/unmap churns the compositor's
    // output-enter bookkeeping). Click passthrough while closed is handled by `mask`
    // (inside MaskedLayershell) instead of by unmapping.
    MaskedLayershell {
        id: widgetSurface

        screen: Quickshell.screens[0]
        layer: WlrLayer.Overlay
        namespace: "desktop-widgets"
        color: "transparent"
        open: DesktopWidgetsState.open
        // OnDemand grants real keyboard focus to whatever's clicked inside (e.g.
        // NotepadWidget's TextArea) while the surface has no input mask. Known caveat:
        // clicking the bar's toggle icon to close while something here holds focus can
        // eat that first click releasing focus instead of registering on the icon,
        // needing a second click (upstream niri/wlroots OnDemand-release behavior, same
        // class of issue as omarchy#6858) - acceptable trade for notepad actually being
        // typeable.
        keyboardFocus: WlrKeyboardFocus.OnDemand

        anchors {
            top: true
            bottom: true
            left: true
            right: true
        }

        // Panel.qml's Top-layer surface auto-reserves an exclusive zone of Config.barHeight
        // (anchored to one edge only, default exclusionMode), and niri insets this
        // all-edges-anchored Overlay surface by that exclusive zone on its own - no margin
        // needed here. An explicit margins.top: Config.barHeight on top of that double-
        // counted the bar height, leaving a bar-height band of raw, unblurred desktop
        // exposed between the real bar and where the blur actually started.

        // Fresh one-shot screen capture on every real open (not a bounce mid-close - see
        // CloseDelay), driven off DesktopWidgetsState directly now that this surface's own
        // `visible` never changes. BlurredBackdrop defers the actual capture a tick
        // (Qt.callLater) - called synchronously here, the view's recording context isn't
        // realized yet and it silently fails.
        Connections {
            target: DesktopWidgetsState

            function onOpenChanged(): void {
                if (DesktopWidgetsState.open)
                    blur.capture();
            }
        }

        Item {
            id: focusScope

            anchors.fill: parent
            opacity: DesktopWidgetsState.open ? 1 : 0
            scale: DesktopWidgetsState.open ? 1 : 0.96

            readonly property real cellWidth: focusScope.width / Config.widgetGridColumns
            readonly property real cellHeight: focusScope.height / Config.widgetGridRowCount
            // Same gutter token as LockGrid.qml's grid.
            readonly property real gutter: Config.spacingLarge
            readonly property real halfGutter: focusScope.gutter / 2

            Behavior on opacity {
                NumberAnimation {
                    duration: Config.animationDurationMs
                    easing.type: Easing.OutCubic
                }
            }

            Behavior on scale {
                NumberAnimation {
                    duration: Config.animationDurationMs
                    easing.type: Easing.OutCubic
                }
            }

            // See BlurredBackdrop.qml for why this is a one-shot still frame (captured by
            // the Connections above) rather than a live feed, and why it needs
            // topInset: this surface is inset from the real screen by the bar's exclusive
            // zone, and ScreencopyView always stretches its full-screen capture to fill its
            // own item bounds, so without correcting for that inset the capture would
            // squeeze the whole screen - panel strip included - into the shorter item.
            BlurredBackdrop {
                id: blur

                anchors.fill: parent
                surface: widgetSurface
                topInset: Config.barHeight
            }

            // Light scrim on top of the blur for text legibility.
            Rectangle {
                anchors.fill: parent
                color: Qt.rgba(0, 0, 0, Config.desktopWidgetScrimOpacity)
            }

            // Grid line overlay - same snapping aid as LockGrid.qml's, shown whenever this
            // layer is open since it's only ever open to edit/view widgets, with no separate
            // edit mode of its own.
            Repeater {
                model: Config.widgetGridColumns - 1

                delegate: Rectangle {
                    required property int index

                    x: (index + 1) * focusScope.cellWidth
                    y: 0
                    width: 1
                    height: focusScope.height
                    color: Config.colDivider
                }
            }

            Repeater {
                model: Config.widgetGridRowCount - 1

                delegate: Rectangle {
                    required property int index

                    x: 0
                    y: (index + 1) * focusScope.cellHeight
                    width: focusScope.width
                    height: 1
                    color: Config.colDivider
                }
            }

            Repeater {
                model: ShellSettings.desktopWidgets

                delegate: Rectangle {
                    id: box

                    required property var modelData

                    x: modelData.col * focusScope.cellWidth + focusScope.halfGutter
                    y: modelData.row * focusScope.cellHeight + focusScope.halfGutter
                    width: modelData.colSpan * focusScope.cellWidth - focusScope.gutter
                    height: modelData.rowSpan * focusScope.cellHeight - focusScope.gutter
                    radius: Config.radiusMedium
                    clip: true
                    color: Qt.rgba(Config.colSurface.r, Config.colSurface.g, Config.colSurface.b, Config.surfaceOpacity)
                    border.width: Config.borderWidth
                    border.color: dragArea.drag.active || resizeArea.pressed ? Config.colBorderAccent : Config.colBorder

                    // Same snap-back behavior as LockGrid.qml's boxes - only animates once
                    // the drag/resize that moved it has actually ended.
                    Behavior on x {
                        enabled: !dragArea.drag.active
                        NumberAnimation {
                            duration: Config.animationDurationMs
                            easing.type: Easing.OutCubic
                        }
                    }

                    Behavior on y {
                        enabled: !dragArea.drag.active
                        NumberAnimation {
                            duration: Config.animationDurationMs
                            easing.type: Easing.OutCubic
                        }
                    }

                    Behavior on width {
                        enabled: !resizeArea.pressed
                        NumberAnimation {
                            duration: Config.animationDurationMs
                            easing.type: Easing.OutCubic
                        }
                    }

                    Behavior on height {
                        enabled: !resizeArea.pressed
                        NumberAnimation {
                            duration: Config.animationDurationMs
                            easing.type: Easing.OutCubic
                        }
                    }

                    // Tracks hover independent of the drag/resize MouseAreas below (which
                    // only cover part of the box) so the resize handle can stay hidden until
                    // the pointer is actually over the widget.
                    HoverHandler {
                        id: boxHover
                    }

                    Loader {
                        id: widgetLoader

                        anchors.fill: parent
                        sourceComponent: WidgetRegistry.components[box.modelData.type] ?? null

                        // See LockGrid.qml's identical Bindings - a Loader doesn't pass its
                        // own size on to the item it loads.
                        Binding {
                            target: widgetLoader.item
                            property: "width"
                            value: widgetLoader.width
                            when: widgetLoader.item !== null
                        }

                        Binding {
                            target: widgetLoader.item
                            property: "height"
                            value: widgetLoader.height
                            when: widgetLoader.item !== null
                        }

                        // Only NotepadWidget has a noteKey property - gated on type too,
                        // or this would warn on every other widget about assigning a
                        // non-existent property.
                        Binding {
                            target: widgetLoader.item
                            property: "noteKey"
                            value: box.modelData.id
                            when: widgetLoader.item !== null && box.modelData.type === "notepad"
                        }

                        // No `size` Binding needed here - WidgetLayout already defaults to
                        // "large" (see Config.widgetSizes), which is what every widget
                        // hosted in its own dedicated, resizable box should use. NewsWidget
                        // (not WidgetLayout-rooted) has no such property at all, so binding
                        // one in unconditionally like this would warn on it specifically.
                    }

                    // Covers the whole box so a widget can be dragged from anywhere on it,
                    // at the cost of swallowing clicks meant for the widget's own interactive
                    // bits (e.g. notifications' "Clear all") - an acceptable trade for those
                    // being glanceable widgets. Notepad only gets a header-sized drag strip
                    // so the rest of the box is free for clicks to reach its TextArea (it can
                    // actually take keyboard focus now - see keyboardFocus above).
                    MouseArea {
                        id: dragArea

                        readonly property bool headerOnly: box.modelData.type === "notepad"

                        anchors.left: parent.left
                        anchors.right: parent.right
                        anchors.top: parent.top
                        anchors.leftMargin: Config.desktopWidgetResizeHandleSize
                        anchors.rightMargin: Config.desktopWidgetResizeHandleSize
                        anchors.topMargin: Config.desktopWidgetResizeHandleSize
                        height: headerOnly ? Config.desktopWidgetDragHandleHeight : (box.height - Config.desktopWidgetResizeHandleSize * 2)
                        drag.target: box
                        drag.axis: Drag.XAndYAxis
                        drag.minimumX: focusScope.halfGutter
                        drag.minimumY: focusScope.halfGutter
                        drag.maximumX: focusScope.width - box.width - focusScope.halfGutter
                        drag.maximumY: focusScope.height - box.height - focusScope.halfGutter
                        cursorShape: Qt.SizeAllCursor

                        onReleased: {
                            const col = Math.round((box.x - focusScope.halfGutter) / focusScope.cellWidth);
                            const row = Math.round((box.y - focusScope.halfGutter) / focusScope.cellHeight);
                            ShellSettings.updateDesktopWidgetRect(box.modelData.id, col, row, box.modelData.colSpan, box.modelData.rowSpan);
                        }
                    }

                    Rectangle {
                        id: resizeHandle

                        anchors.right: parent.right
                        anchors.bottom: parent.bottom
                        width: Config.desktopWidgetResizeHandleSize
                        height: Config.desktopWidgetResizeHandleSize
                        color: Config.colBorderAccent
                        opacity: 0.6
                        // Hidden until hovered, but stays up through an active resize even
                        // if the pointer slips off it mid-drag.
                        visible: boxHover.hovered || resizeArea.pressed

                        MouseArea {
                            id: resizeArea

                            property point lastGlobal

                            anchors.fill: parent
                            cursorShape: Qt.SizeFDiagCursor

                            onPressed: mouse => resizeArea.lastGlobal = resizeArea.mapToGlobal(mouse.x, mouse.y)
                            onPositionChanged: mouse => {
                                if (!resizeArea.pressed)
                                    return;
                                const g = resizeArea.mapToGlobal(mouse.x, mouse.y);
                                box.width = Math.max(focusScope.cellWidth - focusScope.gutter, Math.min(box.width + (g.x - resizeArea.lastGlobal.x), focusScope.width - focusScope.halfGutter - box.x));
                                box.height = Math.max(focusScope.cellHeight - focusScope.gutter, Math.min(box.height + (g.y - resizeArea.lastGlobal.y), focusScope.height - focusScope.halfGutter - box.y));
                                resizeArea.lastGlobal = g;
                            }
                            onReleased: {
                                const colSpan = Math.max(1, Math.round((box.width + focusScope.gutter) / focusScope.cellWidth));
                                const rowSpan = Math.max(1, Math.round((box.height + focusScope.gutter) / focusScope.cellHeight));
                                ShellSettings.updateDesktopWidgetRect(box.modelData.id, box.modelData.col, box.modelData.row, colSpan, rowSpan);
                            }
                        }
                    }
                }
            }
        }
    }
}
