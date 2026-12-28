pragma Singleton
import Quickshell
import Quickshell.Io

// Lets a keybind open the info panel (clock/notifications). The panel exists once per
// monitor, so the IPC target lives here and only the instance on the focused output reacts.
Singleton {
    id: root

    signal toggleRequested

    IpcHandler {
        target: "infopanel"

        function toggle(): void {
            root.toggleRequested();
        }
    }
}
