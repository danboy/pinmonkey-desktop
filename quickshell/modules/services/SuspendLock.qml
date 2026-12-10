import Quickshell
import Quickshell.Io

// Locks the session before the system actually suspends (lid close goes through this too,
// since logind's lid-switch action is "suspend" - see /etc/systemd/logind.conf). Watches
// logind's own PrepareForSleep signal rather than a systemd-sleep script, so it runs in the
// user session with no root/env-forwarding games to reach the Wayland/quickshell IPC socket.
Scope {
    id: root

    property bool sawPrepareForSleep: false

    function handleLine(line) {
        if (line.includes("member=PrepareForSleep")) {
            root.sawPrepareForSleep = true;
            return;
        }
        if (!root.sawPrepareForSleep)
            return;
        root.sawPrepareForSleep = false;
        if (line.trim() === "boolean true")
            Quickshell.execDetached(["quickshell", "ipc", "call", "--", "lock", "lock"]);
    }

    Process {
        command: ["dbus-monitor", "--system", "type='signal',interface='org.freedesktop.login1.Manager',member='PrepareForSleep'"]
        running: true

        stdout: SplitParser {
            onRead: line => root.handleLine(line)
        }
    }
}
