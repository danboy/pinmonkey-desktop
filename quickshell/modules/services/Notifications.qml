pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Services.Notifications

// A single shared NotificationServer so only one DBus notification service is
// ever registered, even though multiple widgets (control center, lock screen)
// display the tracked notification list.
Singleton {
    id: root

    readonly property alias trackedNotifications: server.trackedNotifications

    // What the pending window lookup below is looking for - plain values copied out up front,
    // since the notification itself is usually destroyed by the time it runs.
    property var focusNames: []
    property bool focusUrgentOnly: false
    property var launchEntry: null

    function clearAll() {
        // Snapshot first - dismiss() removes its notification from trackedNotifications.values
        // immediately, so iterating that live array directly skips every other entry as it
        // shifts out from under the loop.
        const all = [...server.trackedNotifications.values];
        for (const n of all)
            n.dismiss();
    }

    function desktopEntryFor(n) {
        const id = n.desktopEntry || n.appName;
        return id ? DesktopEntries.heuristicLookup(id) : null;
    }

    // Best available picture: the sender's image (avatar, album art), its icon, then the icon
    // of the app it came from.
    function iconSource(n) {
        const fallback = "dialog-information-symbolic";
        if (!n)
            return Quickshell.iconPath(fallback);
        if (n.image)
            return n.image;
        const icon = n.appIcon || (root.desktopEntryFor(n)?.icon ?? "");
        if (icon.startsWith("/"))
            return "file://" + icon;
        if (icon.includes("://"))
            return icon;
        return Quickshell.iconPath(icon || fallback, fallback);
    }

    // Per the notification spec, "default" is what clicking the body does; the rest are buttons.
    function defaultAction(n) {
        return n.actions.find(a => a.identifier === "default") ?? null;
    }

    function buttonActions(n) {
        return n ? n.actions.filter(a => a.identifier !== "default" && a.text.length > 0) : [];
    }

    // Clicking a notification: tell the app (so it can jump to the right chat/tab), then bring
    // its window forward. With no default action and no window, launch the app instead.
    function activate(n) {
        if (!n)
            return;
        const action = root.defaultAction(n);
        root.prepareFocus(n, false);
        root.launchEntry = action ? null : root.desktopEntryFor(n);
        PopupCoordinator.closeAll();
        NotificationToast.hide();
        if (action)
            action.invoke();
        else
            n.dismiss();
        focusDelay.restart();
    }

    // Buttons may be things like "Mark as read", so only follow up with focus if the app
    // itself asked for attention.
    function invokeAction(n, action) {
        root.prepareFocus(n, true);
        root.launchEntry = null;
        NotificationToast.hide();
        action.invoke();
        focusDelay.restart();
    }

    function prepareFocus(n, urgentOnly) {
        const entry = root.desktopEntryFor(n);
        const names = [n.desktopEntry, n.appName, entry?.id, entry?.startupClass];
        root.focusNames = names.reduce((keys, s) => keys.concat(root.nameKeys(s)), []);
        root.focusUrgentOnly = urgentOnly;
    }

    // "com.mitchellh.ghostty" -> ["commitchellhghostty", "ghostty"], "Google Chrome" and
    // "google-chrome" -> ["googlechrome"].
    function nameKeys(name) {
        const s = (name || "").toLowerCase().replace(/\.desktop$/, "");
        const strip = t => t.replace(/[^a-z0-9]/g, "");
        return [...new Set([strip(s), strip(s.split(".").pop())])].filter(k => k.length > 0);
    }

    function focusFrom(windows) {
        const matches = windows.filter(w => root.nameKeys(w.app_id).some(k => root.focusNames.includes(k)));
        const stamp = w => (w.focus_timestamp?.secs ?? 0) + (w.focus_timestamp?.nanos ?? 0) / 1e9;
        matches.sort((a, b) => stamp(b) - stamp(a));

        // An app that tried to raise itself gets marked urgent by niri (no activation token
        // to honor), which singles out the right window when it has several.
        const target = matches.find(w => w.is_urgent) ?? (root.focusUrgentOnly ? null : matches[0]);
        if (target)
            Quickshell.execDetached(["niri", "msg", "action", "focus-window", "--id", String(target.id)]);
        else if (matches.length === 0 && root.launchEntry)
            root.launchEntry.execute();
        root.launchEntry = null;
    }

    // Gives the app a moment to react to the action before picking a window.
    Timer {
        id: focusDelay

        interval: 200
        onTriggered: windowsProcess.running = true
    }

    Process {
        id: windowsProcess

        command: ["niri", "msg", "--json", "windows"]

        stdout: StdioCollector {
            onStreamFinished: {
                try {
                    root.focusFrom(JSON.parse(text));
                } catch (e) {
                    console.warn("Notifications: could not read window list", e);
                }
            }
        }
    }

    NotificationServer {
        id: server

        keepOnReload: true
        bodySupported: true
        actionsSupported: true
        imageSupported: true

        // NotificationServer disposes a notification right after this signal returns unless a
        // handler explicitly claims it via `tracked = true` - without this, every notification
        // vanishes silently (no `closed` signal, just gone) and never reaches trackedNotifications
        // or the toast below. Do Not Disturb piggybacks on the same flag: leaving it untracked
        // still lets the DBus call return normally for the sender, it just never shows up here.
        onNotification: notification => {
            notification.tracked = !ShellSettings.notificationsDndEnabled;
            NotificationToast.show(notification);
        }
    }
}
