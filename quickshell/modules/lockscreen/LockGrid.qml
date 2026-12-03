import QtQuick
import qs
import qs.modules.services

// Full-screen lock dashboard on a fixed Config.widgetGridColumns x Config.widgetGridRowCount
// snap grid - the same grid DesktopWidgetLayer.qml uses. Right-click toggles edit mode; in edit mode each widget can be dragged and
// resized (mirrors DesktopWidgetLayer.qml's free-form drag/resize), snapping to the nearest
// grid cell on release. Outside edit mode widgets take no mouse input at all, same as before
// the grid became draggable. `editMode` is read by LockScreen.qml too, which swaps the clock
// for the edit instructions/add-widget picker while it's on - putting that UI here instead
// used to get painted over by the widget boxes themselves (later Repeater, higher z).
Item {
    id: root

    property bool editMode: false

    readonly property real cellWidth: root.width / Config.widgetGridColumns
    readonly property real cellHeight: root.height / Config.widgetGridRowCount
    // Gutter between widgets, split evenly on each side of a cell boundary - same token the
    // old GridLayout-based grid used for its columnSpacing/rowSpacing.
    readonly property real gutter: Config.spacingLarge
    readonly property real halfGutter: root.gutter / 2

    // acceptedButtons defaults to LeftButton on the drag/resize MouseAreas below, so a
    // right-click always falls through to this one underneath - including while the
    // pointer is over a widget - letting the user toggle back out of edit mode from
    // anywhere on the grid.
    MouseArea {
        anchors.fill: parent
        acceptedButtons: Qt.RightButton
        onClicked: root.editMode = !root.editMode
    }

    // Grid line overlay, visible only while editing - a plain visual snapping aid.
    Item {
        anchors.fill: parent
        visible: root.editMode

        Repeater {
            model: Config.widgetGridColumns - 1

            delegate: Rectangle {
                required property int index

                x: (index + 1) * root.cellWidth
                y: 0
                width: 1
                height: root.height
                color: Config.colDivider
            }
        }

        Repeater {
            model: Config.widgetGridRowCount - 1

            delegate: Rectangle {
                required property int index

                x: 0
                y: (index + 1) * root.cellHeight
                width: root.width
                height: 1
                color: Config.colDivider
            }
        }
    }

    Repeater {
        model: ShellSettings.lockWidgets

        delegate: Rectangle {
            id: box

            required property var modelData

            x: modelData.col * root.cellWidth + root.halfGutter
            y: modelData.row * root.cellHeight + root.halfGutter
            width: modelData.colSpan * root.cellWidth - root.gutter
            height: modelData.rowSpan * root.cellHeight - root.gutter
            clip: true
            color: "transparent"
            border.width: Config.borderWidth
            border.color: root.editMode && (dragArea.drag.active || resizeArea.pressed) ? Config.colBorderAccent : Config.colText

            // Only snaps back visually when not actively being dragged/resized - otherwise
            // the Behavior would fight the live drag/resize position every frame.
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

            // Tracks hover independent of the drag/resize MouseAreas below (which only cover
            // part of the box) so the resize handle can stay hidden until actually hovered.
            HoverHandler {
                id: boxHover

                enabled: root.editMode
            }

            Loader {
                id: widgetLoader

                anchors.fill: parent
                sourceComponent: WidgetRegistry.components[box.modelData.type] ?? null

                // A Loader doesn't pass its own size on to the item it loads.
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

                // Only NotepadWidget has a noteKey property - gated on type too, or this
                // would warn on every other widget about assigning a non-existent property.
                Binding {
                    target: widgetLoader.item
                    property: "noteKey"
                    value: box.modelData.id
                    when: widgetLoader.item !== null && box.modelData.type === "notepad"
                }
            }

            // Disabled outside edit mode so a widget's own interactive bits (e.g.
            // notepad's TextArea) keep getting clicks normally; enabled, it covers the
            // whole box minus the resize handle corner so the widget can be dragged from
            // anywhere on it.
            MouseArea {
                id: dragArea

                enabled: root.editMode
                anchors.fill: parent
                anchors.rightMargin: Config.desktopWidgetResizeHandleSize
                anchors.bottomMargin: Config.desktopWidgetResizeHandleSize
                drag.target: box
                drag.axis: Drag.XAndYAxis
                drag.minimumX: root.halfGutter
                drag.minimumY: root.halfGutter
                drag.maximumX: root.width - box.width - root.halfGutter
                drag.maximumY: root.height - box.height - root.halfGutter
                cursorShape: Qt.SizeAllCursor

                onReleased: {
                    const col = Math.round((box.x - root.halfGutter) / root.cellWidth);
                    const row = Math.round((box.y - root.halfGutter) / root.cellHeight);
                    ShellSettings.updateLockWidgetRect(box.modelData.id, col, row, box.modelData.colSpan, box.modelData.rowSpan);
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
                // Hidden until hovered, but stays up through an active resize even if the
                // pointer slips off it mid-drag.
                visible: root.editMode && (boxHover.hovered || resizeArea.pressed)

                MouseArea {
                    id: resizeArea

                    property point lastGlobal

                    enabled: root.editMode
                    anchors.fill: parent
                    cursorShape: Qt.SizeFDiagCursor

                    onPressed: mouse => resizeArea.lastGlobal = resizeArea.mapToGlobal(mouse.x, mouse.y)
                    onPositionChanged: mouse => {
                        if (!resizeArea.pressed)
                            return;
                        const g = resizeArea.mapToGlobal(mouse.x, mouse.y);
                        box.width = Math.max(root.cellWidth - root.gutter, Math.min(box.width + (g.x - resizeArea.lastGlobal.x), root.width - root.halfGutter - box.x));
                        box.height = Math.max(root.cellHeight - root.gutter, Math.min(box.height + (g.y - resizeArea.lastGlobal.y), root.height - root.halfGutter - box.y));
                        resizeArea.lastGlobal = g;
                    }
                    onReleased: {
                        const colSpan = Math.max(1, Math.round((box.width + root.gutter) / root.cellWidth));
                        const rowSpan = Math.max(1, Math.round((box.height + root.gutter) / root.cellHeight));
                        ShellSettings.updateLockWidgetRect(box.modelData.id, box.modelData.col, box.modelData.row, colSpan, rowSpan);
                    }
                }
            }

            // Last sibling, so it paints (and takes clicks) over dragArea beneath it -
            // otherwise a click here would just start a drag instead of removing the widget.
            Rectangle {
                id: removeButton

                anchors.top: parent.top
                anchors.right: parent.right
                anchors.margins: Config.spacingXSmall
                width: Config.desktopWidgetResizeHandleSize
                height: Config.desktopWidgetResizeHandleSize
                radius: Config.radiusSmall
                color: Config.colSurfaceVariant
                border.width: Config.borderWidth
                border.color: Config.colDanger
                visible: root.editMode

                Text {
                    anchors.centerIn: parent
                    text: "×"
                    font.family: Config.fontFamily
                    font.pixelSize: Config.fontSizeCaption
                    color: Config.colDanger
                }

                MouseArea {
                    anchors.fill: parent
                    cursorShape: Qt.PointingHandCursor
                    onClicked: ShellSettings.removeLockWidget(box.modelData.id)
                }
            }
        }
    }
}
