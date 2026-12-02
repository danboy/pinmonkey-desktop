import QtQuick
import Quickshell
import Quickshell.Io

// Remembers each output's orientation across sessions. `niri msg output ... transform` is
// temporary (lost when niri exits), so the last value is kept in ShellSettings and re-applied
// the first time an output is seen. Watches the actual screens rather than hooking the
// settings page, so rotations from niri keybinds are remembered too.
Scope {
    id: root

    // Outputs already restored this run; from then on their changes are recorded.
    property var seen: ({})

    function sync() {
        if (ShellSettings.loaded)
            debounce.restart();
    }

    // JSON spells these "Normal"/"90"/"Flipped90"; the CLI wants "normal"/"90"/"flipped-90".
    function cliTransform(transform) {
        return transform.toLowerCase().replace(/^flipped-?(?=\d)/, "flipped-");
    }

    function handle(outputs) {
        const seen = {};
        const saved = Object.assign({}, ShellSettings.outputTransforms);
        let changed = false;

        for (const name of Object.keys(outputs)) {
            // Disabled outputs have no transform to read; keep whatever we knew.
            if (!outputs[name].logical) {
                if (root.seen[name])
                    seen[name] = true;
                continue;
            }
            const current = root.cliTransform(outputs[name].logical.transform);
            if (!root.seen[name] && saved[name] && saved[name] !== current) {
                Quickshell.execDetached(["niri", "msg", "output", name, "transform", saved[name]]);
            } else if (saved[name] !== current) {
                saved[name] = current;
                changed = true;
            }
            seen[name] = true;
        }

        root.seen = seen;
        if (changed)
            ShellSettings.outputTransforms = saved;
    }

    Component.onCompleted: root.sync()

    Connections {
        target: ShellSettings
        function onLoadedChanged() {
            root.sync();
        }
    }

    Connections {
        target: Quickshell
        function onScreensChanged() {
            root.sync();
        }
    }

    Variants {
        model: Quickshell.screens

        delegate: Connections {
            required property ShellScreen modelData

            target: modelData
            function onOrientationChanged() {
                root.sync();
            }
            function onWidthChanged() {
                root.sync();
            }
            function onHeightChanged() {
                root.sync();
            }
        }
    }

    Timer {
        id: debounce

        interval: 300
        onTriggered: query.running = true
    }

    Process {
        id: query

        command: ["niri", "msg", "--json", "outputs"]

        stdout: StdioCollector {
            onStreamFinished: {
                let data;
                try {
                    data = JSON.parse(text);
                } catch (e) {
                    return;
                }
                root.handle(data);
            }
        }
    }
}
