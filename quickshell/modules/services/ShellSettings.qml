pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io
import qs

// Small, user-configurable preferences that need to persist across restarts (unlike
// Config.qml, which is all compile-time-fixed readonly design tokens). Backed by a local,
// gitignored JSON file at the repo root - not a niri/system setting, so it has nothing to do
// with NiriConfig.qml.
Singleton {
    id: root

    readonly property string settingsPath: Quickshell.env("HOME") + "/Projects/pinmonkey-desktop/.shell-settings.json"

    property bool loaded: false
    property bool idleLockEnabled: true
    property int idleLockMinutes: 10
    property bool notificationsDndEnabled: false
    property bool stayAwakeEnabled: false
    property bool use24HourClock: false
    // Last orientation per output name, in `niri msg output` spelling (see OutputMemory.qml).
    property var outputTransforms: ({})

    // Each lock screen widget owns an absolute cell rect on the Config.widgetGridColumns x
    // Config.widgetGridRowCount snap grid (edited by dragging/resizing directly on the lock
    // screen - see LockGrid.qml), rather than being slotted into fixed columns-per-row.
    property var lockWidgets: [
        {
            id: "weather",
            type: "weather",
            col: 0,
            row: 0,
            colSpan: 3,
            rowSpan: 2
        },
        {
            id: "news",
            type: "news",
            col: 3,
            row: 0,
            colSpan: 5,
            rowSpan: 2
        },
        {
            id: "holiday",
            type: "holiday",
            col: 0,
            row: 2,
            colSpan: 3,
            rowSpan: 2
        },
        {
            id: "transit",
            type: "transit",
            col: 3,
            row: 2,
            colSpan: 5,
            rowSpan: 2
        },
        {
            id: "calendar",
            type: "calendar",
            col: 0,
            row: 4,
            colSpan: 5,
            rowSpan: 2
        },
        {
            id: "notifications",
            type: "notifications",
            col: 5,
            row: 4,
            colSpan: 3,
            rowSpan: 2
        }
    ]

    function addLockWidget(type) {
        const id = Date.now().toString(36) + Math.random().toString(36).slice(2, 6);
        root.lockWidgets = [...root.lockWidgets, {
                id,
                type,
                col: 0,
                row: 0,
                colSpan: 2,
                rowSpan: 2
            }];
    }

    function removeLockWidget(id) {
        root.lockWidgets = root.lockWidgets.filter(w => w.id !== id);
        if (Object.prototype.hasOwnProperty.call(root.notepadNotes, id)) {
            const notes = Object.assign({}, root.notepadNotes);
            delete notes[id];
            root.notepadNotes = notes;
        }
    }

    // Clamps to the grid bounds so a drag/resize that overshoots the edge (or a stale
    // colSpan/rowSpan from before a resize) can never leave a widget partly off-grid. Shared
    // by both grids (see updateDesktopWidgetRect below) since they're the same
    // Config.widgetGridColumns x Config.widgetGridRowCount grid.
    function clampRect(col, row, colSpan, rowSpan) {
        colSpan = Math.max(1, Math.min(colSpan, Config.widgetGridColumns));
        rowSpan = Math.max(1, Math.min(rowSpan, Config.widgetGridRowCount));
        col = Math.max(0, Math.min(col, Config.widgetGridColumns - colSpan));
        row = Math.max(0, Math.min(row, Config.widgetGridRowCount - rowSpan));
        return {
            col,
            row,
            colSpan,
            rowSpan
        };
    }

    function updateLockWidgetRect(id, col, row, colSpan, rowSpan) {
        const rect = root.clampRect(col, row, colSpan, rowSpan);
        root.lockWidgets = root.lockWidgets.map(w => w.id === id ? Object.assign({}, w, rect) : w);
    }

    // Widgets shown on the desktop widget layer (see DesktopWidgetLayer.qml), on the same
    // Config.widgetGridColumns x Config.widgetGridRowCount snap grid as the lock screen's
    // lockWidgets above - just a different surface size, so the same col/row cell is a
    // different pixel rect on each.
    property var desktopWidgets: []

    function addDesktopWidget(type) {
        const id = Date.now().toString(36) + Math.random().toString(36).slice(2, 6);
        root.desktopWidgets = [...root.desktopWidgets, {
                id,
                type,
                col: 0,
                row: 0,
                colSpan: 2,
                rowSpan: 2
            }];
    }

    function removeDesktopWidget(id) {
        root.desktopWidgets = root.desktopWidgets.filter(w => w.id !== id);
        if (Object.prototype.hasOwnProperty.call(root.notepadNotes, id)) {
            const notes = Object.assign({}, root.notepadNotes);
            delete notes[id];
            root.notepadNotes = notes;
        }
    }

    function updateDesktopWidgetRect(id, col, row, colSpan, rowSpan) {
        const rect = root.clampRect(col, row, colSpan, rowSpan);
        root.desktopWidgets = root.desktopWidgets.map(w => w.id === id ? Object.assign({}, w, rect) : w);
    }

    // Notepad widget contents, keyed by whichever caller owns the key (the desktop widget's
    // own id, or a "row:column" key for a lock grid cell - see NotepadWidget.qml's noteKey).
    property var notepadNotes: ({})

    function setNotepadText(key, text) {
        const notes = Object.assign({}, root.notepadNotes);
        notes[key] = text;
        root.notepadNotes = notes;
    }

    function save() {
        // Don't overwrite the file with defaults before we've actually read whatever's
        // already there - onLoaded/onLoadFailed below always fires first and flips this.
        if (!root.loaded)
            return;
        file.setText(JSON.stringify({
            idleLockEnabled: root.idleLockEnabled,
            idleLockMinutes: root.idleLockMinutes,
            notificationsDndEnabled: root.notificationsDndEnabled,
            stayAwakeEnabled: root.stayAwakeEnabled,
            use24HourClock: root.use24HourClock,
            outputTransforms: root.outputTransforms,
            lockWidgets: root.lockWidgets,
            desktopWidgets: root.desktopWidgets,
            notepadNotes: root.notepadNotes
        }, null, 2));
    }

    onIdleLockEnabledChanged: root.save()
    onIdleLockMinutesChanged: root.save()
    onNotificationsDndEnabledChanged: root.save()
    onStayAwakeEnabledChanged: root.save()
    onUse24HourClockChanged: root.save()
    onOutputTransformsChanged: root.save()
    onLockWidgetsChanged: root.save()
    onDesktopWidgetsChanged: root.save()
    onNotepadNotesChanged: root.save()

    FileView {
        id: file

        path: root.settingsPath
        watchChanges: true

        onLoaded: {
            try {
                const data = JSON.parse(text());
                if (typeof data.idleLockEnabled === "boolean")
                    root.idleLockEnabled = data.idleLockEnabled;
                if (typeof data.idleLockMinutes === "number")
                    root.idleLockMinutes = data.idleLockMinutes;
                if (typeof data.notificationsDndEnabled === "boolean")
                    root.notificationsDndEnabled = data.notificationsDndEnabled;
                if (typeof data.stayAwakeEnabled === "boolean")
                    root.stayAwakeEnabled = data.stayAwakeEnabled;
                if (typeof data.use24HourClock === "boolean")
                    root.use24HourClock = data.use24HourClock;
                if (data.outputTransforms && typeof data.outputTransforms === "object")
                    root.outputTransforms = data.outputTransforms;
                if (Array.isArray(data.lockWidgets))
                    root.lockWidgets = data.lockWidgets;
                if (Array.isArray(data.desktopWidgets))
                    // Migrates widgets saved before desktopWidgets moved from a freeform
                    // pixel rect to col/row grid cells (same format as lockWidgets) - any
                    // entry still carrying the old x/y/width/height shape resets to a
                    // default cell rather than rendering at NaN.
                    root.desktopWidgets = data.desktopWidgets.map(w => typeof w.col === "number" ? w : Object.assign({}, w, {
                            col: 0,
                            row: 0,
                            colSpan: 2,
                            rowSpan: 2
                        }));
                if (data.notepadNotes && typeof data.notepadNotes === "object")
                    root.notepadNotes = data.notepadNotes;
            } catch (e) {
                console.log("ShellSettings: parse error", e);
            }
            root.loaded = true;
        }

        onLoadFailed: error => {
            // First run - no file yet. Use the defaults above and create it.
            root.loaded = true;
            root.save();
        }
    }
}
