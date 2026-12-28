pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io

// Clipboard history, stored by cliphist and fed by a `wl-paste --watch` this shell keeps
// running. cliphist itself skips anything a password manager marks as sensitive.
Singleton {
    id: root

    property bool open: false
    property bool available: false
    // [{id, text, image}], newest first. `image` is the format ("png", ...) or "" for text.
    property var entries: []

    // Decoded image previews. Per-user and in memory; removed again when the panel closes.
    readonly property string previewDir: Quickshell.env("XDG_RUNTIME_DIR") + "/pinmonkey-clipboard"

    function show() {
        availabilityCheck.running = true;
        root.refresh();
        root.open = true;
    }

    function refresh() {
        listProcess.running = true;
    }

    function parse(output) {
        const list = [];
        for (const line of output.split("\n")) {
            const tab = line.indexOf("\t");
            if (tab < 0)
                continue;
            const text = line.slice(tab + 1);
            const image = text.match(/^\[\[ binary data (.+) (png|jpe?g|gif|bmp|webp|tiff) (\d+x\d+) \]\]$/);
            list.push({
                id: line.slice(0, tab),
                text: image ? "Image · " + image[3] + " · " + image[1] : text.trim(),
                image: image ? image[2] : ""
            });
        }
        return list;
    }

    function copy(entry) {
        // Explicit type: left to guess, wl-copy can label code snippets as something apps
        // refuse to paste.
        const type = entry.image ? "image/" + entry.image.replace("jpg", "jpeg") : "text/plain";
        Quickshell.execDetached(["sh", "-c", "cliphist decode \"$1\" | wl-copy --type \"$2\"", "sh", entry.id, type]);
    }

    function remove(entry) {
        root.entries = root.entries.filter(e => e.id !== entry.id);
        Quickshell.execDetached(["sh", "-c", "printf '%s\\t\\n' \"$1\" | cliphist delete", "sh", entry.id]);
    }

    function clear() {
        root.entries = [];
        Quickshell.execDetached(["sh", "-c", "cliphist wipe"]);
    }

    function dropPreviews() {
        Quickshell.execDetached(["rm", "-rf", "--", root.previewDir]);
    }

    Component.onCompleted: availabilityCheck.running = true

    Process {
        id: availabilityCheck

        command: ["sh", "-c", "command -v cliphist && command -v wl-paste"]
        onExited: exitCode => {
            root.available = exitCode === 0;
            if (root.available)
                watcher.running = true;
        }
    }

    Process {
        id: watcher

        command: ["wl-paste", "--watch", "sh", "-c", "exec cliphist -max-items 300 store"]
        onExited: restartTimer.restart()
    }

    Timer {
        id: restartTimer

        interval: 3000
        onTriggered: availabilityCheck.running = true
    }

    Process {
        id: listProcess

        command: ["sh", "-c", "cliphist -preview-width 200 list"]

        stdout: StdioCollector {
            onStreamFinished: root.entries = root.parse(text)
        }
    }
}
