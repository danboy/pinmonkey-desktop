import QtQuick
import QtQuick.Layouts
import QtQuick.Controls
import Quickshell
import Quickshell.Widgets
import Quickshell.Bluetooth
import qs
import qs.modules.components

Item {
    id: root

    readonly property var adapter: Bluetooth.defaultAdapter
    readonly property bool powered: adapter?.enabled ?? false

    readonly property var pairedDevices: root.adapter ? root.adapter.devices.values.filter(d => d.paired) : []
    readonly property var otherDevices: root.adapter ? root.adapter.devices.values.filter(d => !d.paired) : []

    // Identifies which rows should be listed. `rows` is only rebuilt when this string changes,
    // so unrelated property churn (a device list notify that changes nothing visible) keeps
    // the SAME array instance - a new instance on every poll is what made the ListView reset
    // its scroll position to the top on each update.
    readonly property string rowsKey: root.powered ? root.adapter.discovering + "|" + root.pairedDevices.map(d => d.address).join(",") + "|" + root.otherDevices.map(d => d.address).join(",") : ""

    // Flattened [header, device, ...] list so the whole panel scrolls as one view, grouped
    // like GNOME/macOS: paired devices first, then nearby devices still available to pair.
    property var rows: []

    // Set while the details popup (below) is open for a paired device.
    property var detailsDevice: null

    onRowsKeyChanged: root.rows = root.buildRows()

    function buildRows() {
        if (!root.powered)
            return [];

        const list = [];
        if (root.pairedDevices.length > 0) {
            list.push({
                kind: "header",
                label: "My Devices"
            });
            for (const d of root.pairedDevices)
                list.push({
                    kind: "device",
                    device: d
                });
        }

        list.push({
            kind: "header",
            label: root.adapter.discovering ? "Other Devices · Searching…" : "Other Devices"
        });
        if (root.otherDevices.length > 0) {
            for (const d of root.otherDevices)
                list.push({
                    kind: "device",
                    device: d
                });
        } else {
            list.push({
                kind: "empty",
                label: root.adapter.discovering ? "Looking for devices…" : "No devices found"
            });
        }
        return list;
    }

    // A not-yet-paired device pairs straight away (as before - BlueZ's own pairing agent
    // handles any PIN exchange outside this popup); a paired one opens the details popup
    // instead of blindly toggling its connection, same as NetworkSettings.qml's connected
    // Wi-Fi networks.
    function activate(device) {
        if (!device.paired) {
            device.pair();
            return;
        }
        root.openDetails(device);
    }

    function statusText(device) {
        if (device.pairing)
            return "Pairing…";
        if (device.state === BluetoothDeviceState.Connecting)
            return "Connecting…";
        if (device.state === BluetoothDeviceState.Disconnecting)
            return "Disconnecting…";
        if (device.connected)
            return device.batteryAvailable ? "Connected · " + Math.round(device.battery * 100) + "%" : "Connected";
        if (device.paired)
            return "Paired";
        return "Available";
    }

    // --- Details popup ---

    function openDetails(device) {
        root.detailsDevice = device;
    }

    function closeAllPopups() {
        root.detailsDevice = null;
    }

    Component.onCompleted: if (adapter)
        adapter.discovering = true
    Component.onDestruction: if (adapter)
        adapter.discovering = false

    onVisibleChanged: if (!visible)
        root.closeAllPopups()

    ColumnLayout {
        anchors.fill: parent
        spacing: Config.spacingSmall

        QuickToggleTile {
            iconName: root.powered ? "network-bluetooth-activated-symbolic" : "network-bluetooth-inactive-symbolic"
            iconFallback: "network-bluetooth-symbolic"
            on: root.powered
            title: "Bluetooth"
            subtitle: root.adapter ? (root.powered ? "On" : "Off") : "No adapter found"
            onToggled: root.adapter.enabled = !root.adapter.enabled
        }

        Divider {}

        ListView {
            Layout.fillWidth: true
            Layout.fillHeight: true
            clip: true
            spacing: Config.spacingXSmall
            visible: root.adapter !== null && root.powered
            model: root.rows

            delegate: Item {
                id: entry

                required property var modelData

                width: ListView.view ? ListView.view.width : implicitWidth
                implicitHeight: modelData.kind === "device" ? deviceRow.implicitHeight : headerText.implicitHeight + Config.spacingMedium

                Text {
                    id: headerText

                    visible: modelData.kind === "header"
                    anchors.left: parent.left
                    anchors.bottom: parent.bottom
                    text: modelData.label ?? ""
                    font.family: Config.fontFamily
                    font.bold: true
                    font.pixelSize: Config.fontSizeCaption
                    color: Config.colSubtext
                }

                Text {
                    visible: modelData.kind === "empty"
                    anchors.left: parent.left
                    anchors.verticalCenter: parent.verticalCenter
                    text: modelData.label ?? ""
                    font.family: Config.fontFamily
                    font.pixelSize: Config.fontSizeCaption
                    color: Config.colSubtext
                }

                SettingsRow {
                    id: deviceRow

                    visible: modelData.kind === "device"
                    width: parent.width

                    iconName: modelData.kind === "device" ? modelData.device.icon : ""
                    iconFallback: "bluetooth-symbolic"
                    title: modelData.kind === "device" ? modelData.device.name : ""
                    subtitle: modelData.kind === "device" ? root.statusText(modelData.device) : ""
                    highlighted: modelData.kind === "device" && modelData.device.connected

                    onClicked: root.activate(modelData.device)

                    IconImage {
                        visible: modelData.kind === "device" && modelData.device.paired
                        source: Quickshell.iconPath("edit-delete-symbolic", "edit-delete")
                        implicitSize: Config.iconSizeSmall

                        MouseArea {
                            anchors.fill: parent
                            cursorShape: Qt.PointingHandCursor
                            onClicked: modelData.device.forget()
                        }
                    }
                }
            }
        }

        Text {
            Layout.fillWidth: true
            visible: root.adapter === null
            text: "No Bluetooth adapter found"
            font.family: Config.fontFamily
            font.pixelSize: Config.fontSizeCaption
            color: Config.colSubtext
        }

        Text {
            Layout.fillWidth: true
            visible: root.adapter !== null && !root.powered
            text: "Turn on Bluetooth to see devices"
            font.family: Config.fontFamily
            font.pixelSize: Config.fontSizeCaption
            color: Config.colSubtext
        }

        Item {
            Layout.fillHeight: true
            visible: !(root.adapter !== null && root.powered)
        }
    }

    // Details for a paired device - address/battery/trust, GNOME-Settings style.
    ModalDialog {
        shown: root.detailsDevice !== null
        iconName: root.detailsDevice ? root.detailsDevice.icon : ""
        iconFallback: "bluetooth-symbolic"
        title: root.detailsDevice ? root.detailsDevice.name : ""
        subtitle: root.detailsDevice ? root.statusText(root.detailsDevice) : ""
        onDismissed: root.closeAllPopups()

        DetailRow {
            label: "Address"
            value: root.detailsDevice ? root.detailsDevice.address : ""
        }

        DetailRow {
            label: "Battery"
            value: root.detailsDevice && root.detailsDevice.batteryAvailable ? Math.round(root.detailsDevice.battery * 100) + "%" : "\u2014"
        }

        DetailRow {
            label: "Trusted"
            value: root.detailsDevice && root.detailsDevice.trusted ? "Yes" : "No"
        }

        footer: [
            PillButton {
                text: "Forget"
                bgColor: Config.colDanger
                textColor: Config.colAccentText
                borderColor: Config.colDanger
                hoverBorderColor: Config.colAccentText
                onClicked: {
                    root.detailsDevice.forget();
                    root.closeAllPopups();
                }
            },
            PillButton {
                text: root.detailsDevice && root.detailsDevice.trusted ? "Untrust" : "Trust"
                onClicked: root.detailsDevice.trusted = !root.detailsDevice.trusted
            },
            Item {
                Layout.fillWidth: true
            },
            PillButton {
                text: "Close"
                onClicked: root.closeAllPopups()
            },
            PillButton {
                text: root.detailsDevice && root.detailsDevice.connected ? "Disconnect" : "Connect"
                bgColor: Config.colAccent
                textColor: Config.colAccentText
                borderColor: Config.colAccent
                hoverBorderColor: Config.colAccentText
                onClicked: {
                    if (root.detailsDevice.connected)
                        root.detailsDevice.disconnect();
                    else
                        root.detailsDevice.connect();
                }
            }
        ]
    }
}
