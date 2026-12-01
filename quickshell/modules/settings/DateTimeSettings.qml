import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Io
import qs
import qs.modules.components
import qs.modules.services

// Backed by `timedatectl` - there's no Quickshell API for system time zone / NTP state,
// same reasoning as DisplaySettings.qml's use of `niri msg output`. The 24-hour clock
// format is purely a shell preference (ShellSettings), not a system setting, so it's the
// only control here that doesn't shell out.
ColumnLayout {
    id: root

    spacing: Config.spacingLarge

    property string timezone: ""
    property bool ntpEnabled: false
    property bool ntpSynchronized: false
    property var timezones: []

    function refreshStatus() {
        statusProcess.running = true;
    }

    function run(args) {
        mutateProcess.command = ["timedatectl"].concat(args);
        mutateProcess.running = true;
    }

    Component.onCompleted: {
        refreshStatus();
        timezonesProcess.running = true;
    }

    SystemClock {
        id: clock

        precision: SystemClock.Seconds
    }

    Process {
        id: statusProcess

        command: ["timedatectl", "show", "-p", "Timezone", "-p", "NTP", "-p", "NTPSynchronized"]

        stdout: StdioCollector {
            onStreamFinished: {
                const data = {};
                for (const line of text.split("\n")) {
                    const i = line.indexOf("=");
                    if (i > 0)
                        data[line.slice(0, i)] = line.slice(i + 1);
                }
                if (data.Timezone)
                    root.timezone = data.Timezone;
                root.ntpEnabled = data.NTP === "yes";
                root.ntpSynchronized = data.NTPSynchronized === "yes";
            }
        }
    }

    Process {
        id: timezonesProcess

        command: ["timedatectl", "list-timezones"]

        stdout: StdioCollector {
            onStreamFinished: root.timezones = text.split("\n").filter(s => s.length > 0)
        }
    }

    Process {
        id: mutateProcess

        onExited: root.refreshStatus()
    }

    // --- Live preview ---
    ColumnLayout {
        Layout.fillWidth: true
        Layout.alignment: Qt.AlignHCenter
        spacing: Config.spacingXSmall

        Text {
            Layout.alignment: Qt.AlignHCenter
            text: Qt.formatDateTime(clock.date, ShellSettings.use24HourClock ? "HH:mm:ss" : "h:mm:ss AP")
            font.family: Config.fontFamily
            font.bold: true
            font.pixelSize: Config.fontSize * 2
            color: Config.colText
        }

        Text {
            Layout.alignment: Qt.AlignHCenter
            text: Qt.formatDateTime(clock.date, "dddd, MMMM d, yyyy")
            font.family: Config.fontFamily
            font.pixelSize: Config.fontSizeCaption
            color: Config.colSubtext
        }
    }

    Divider {}

    QuickToggleTile {
        iconName: "preferences-system-time-symbolic"
        iconFallback: "clock-symbolic"
        on: ShellSettings.use24HourClock
        title: "24-Hour Time"
        subtitle: on ? "13:00" : "1:00 PM"
        onToggled: ShellSettings.use24HourClock = !ShellSettings.use24HourClock
    }

    QuickToggleTile {
        iconName: "network-wired-symbolic"
        iconFallback: "clock-symbolic"
        on: root.ntpEnabled
        title: "Set Automatically"
        subtitle: root.ntpEnabled ? (root.ntpSynchronized ? "Synchronized over the network" : "Waiting to synchronize…") : "Off"
        onToggled: root.run(["set-ntp", root.ntpEnabled ? "false" : "true"])
    }

    Divider {}

    ColumnLayout {
        Layout.fillWidth: true
        spacing: Config.spacingSmall

        Text {
            text: "Time Zone"
            font.family: Config.fontFamily
            font.pixelSize: Config.fontSizeCaption
            color: Config.colSubtext
        }

        DropdownSelect {
            options: root.timezones.map(tz => ({
                label: tz,
                value: tz
            }))
            selectedValue: root.timezone
            onSelected: value => root.run(["set-timezone", value])
        }
    }

    Item {
        Layout.fillHeight: true
    }
}
