import QtQuick
import QtQuick.Layouts
import QtQuick.Controls
import Quickshell
import Quickshell.Io
import Quickshell.Widgets
import Quickshell.Networking
import qs
import qs.modules.components

Item {
    id: root

    readonly property var wifiDevice: {
        for (const d of Networking.devices.values)
            if (d.type === DeviceType.Wifi)
                return d;
        return null;
    }
    property var pendingNetwork: null

    // Set while the details popup (below) is open for a connected network. There's no
    // Quickshell API for IPv4 address/gateway/DNS or for static-IP configuration - same
    // reasoning as DisplaySettings.qml/DateTimeSettings.qml's use of shell tools - so this
    // and everything under "Details popup state" is backed by `nmcli` instead.
    property var detailsNetwork: null
    property string detailsConnectionId: ""
    property string liveAddress: ""
    property string liveGateway: ""
    property var liveDns: []
    property string ipMethod: "auto"
    property string manualAddress: ""
    property string manualGateway: ""
    // DNS is configurable independently of the IPv4 method, same as GNOME Settings: a
    // DHCP-addressed connection can still override just its DNS servers.
    property string dnsMode: "auto"
    property string manualDns: ""
    property bool detailsBusy: false
    property string applyStatus: ""
    property bool applyError: false

    // Password reveal + QR share, both read from the saved connection's secrets via nmcli -
    // the Networking module doesn't expose the PSK at all.
    property string wifiPassword: ""
    property bool showPassword: false
    property bool showQr: false
    property string qrPath: "/tmp/pinmonkey-network-qr.png"
    property int qrVersion: 0

    function wifiIconName(network) {
        const s = network.signalStrength;
        if (s >= 80)
            return "network-wireless-signal-excellent-symbolic";
        if (s >= 55)
            return "network-wireless-signal-good-symbolic";
        if (s >= 30)
            return "network-wireless-signal-ok-symbolic";
        if (s > 0)
            return "network-wireless-signal-weak-symbolic";
        return "network-wireless-signal-none-symbolic";
    }

    function signalLabel(network) {
        const s = network.signalStrength;
        if (s >= 80)
            return "Excellent";
        if (s >= 55)
            return "Good";
        if (s >= 30)
            return "Fair";
        if (s > 0)
            return "Weak";
        return "None";
    }

    function activate(network) {
        if (network.connected) {
            root.openDetails(network);
            return;
        }
        if (!network.known && network.security !== WifiSecurityType.Open) {
            root.pendingNetwork = network;
            popupKeyScope.forceActiveFocus();
            return;
        }
        network.connect();
    }

    function closePopup() {
        root.closeAllPopups();
    }

    // --- Details popup ---

    function openDetails(network) {
        root.detailsNetwork = network;
        root.applyStatus = "";
        root.applyError = false;
        root.wifiPassword = "";
        root.showPassword = false;
        root.showQr = false;
        root.refreshDetails();
        popupKeyScope.forceActiveFocus();
    }

    function closeDetails() {
        root.closeAllPopups();
    }

    // Shared by Escape and both scrims: whichever popup is open (only one at a time in
    // practice), clear it.
    function closeAllPopups() {
        root.pendingNetwork = null;
        pskField.text = "";
        root.detailsNetwork = null;
    }

    function refreshDetails() {
        if (!root.wifiDevice)
            return;
        root.detailsBusy = true;
        deviceInfoProcess.command = ["nmcli", "-t", "-f", "GENERAL.CONNECTION,IP4.ADDRESS,IP4.GATEWAY,IP4.DNS", "device", "show", root.wifiDevice.name];
        deviceInfoProcess.running = true;
    }

    // Escapes SSID/password for the "WIFI:T:...;S:...;P:...;;" QR payload format - a
    // backslash, semicolon, comma, quote or colon inside either must itself be backslashed.
    function qrEscape(s) {
        return s.replace(/([\\;,":])/g, "\\$1");
    }

    function qrPayload() {
        if (!root.detailsNetwork)
            return "";
        const security = root.detailsNetwork.security;
        let type = "WPA";
        if (security === WifiSecurityType.Open)
            type = "nopass";
        else if (security === WifiSecurityType.StaticWep || security === WifiSecurityType.DynamicWep || security === WifiSecurityType.Leap)
            type = "WEP";

        const ssid = root.qrEscape(root.detailsNetwork.name);
        const passPart = type === "nopass" ? "" : "P:" + root.qrEscape(root.wifiPassword) + ";";
        return "WIFI:T:" + type + ";S:" + ssid + ";" + passPart + ";";
    }

    function toggleQr() {
        root.showQr = !root.showQr;
        if (root.showQr)
            root.generateQr();
    }

    function generateQr() {
        const payload = root.qrPayload();
        if (!payload)
            return;
        qrProcess.command = ["qrencode", "-o", root.qrPath, "-s", "6", "-m", "2", payload];
        qrProcess.running = true;
    }

    // Parses nmcli's `-t` colon-separated output into {key: value}, collapsing repeated
    // "KEY[n]:value" fields (multiple IPs/DNS servers) into a {key: [values]} array.
    function parseNmcliTerse(text) {
        const result = {};
        for (const line of text.split("\n")) {
            const i = line.indexOf(":");
            if (i < 0)
                continue;
            let key = line.slice(0, i);
            const value = line.slice(i + 1);
            const m = key.match(/^(.*)\[\d+\]$/);
            if (m) {
                key = m[1];
                if (!result[key])
                    result[key] = [];
                result[key].push(value);
            } else {
                result[key] = value;
            }
        }
        return result;
    }

    // Cleans up user-typed "1.1.1.1, 8.8.8.8" into nmcli's comma-separated form.
    function normalizedDns() {
        return root.manualDns.split(",").map(s => s.trim()).filter(s => s.length > 0).join(",");
    }

    function apply() {
        if (!root.detailsConnectionId)
            return;
        root.applyStatus = "Applying\u2026";
        root.applyError = false;
        modProcess.command = ["nmcli", "con", "mod", root.detailsConnectionId, "ipv4.method", root.ipMethod === "manual" ? "manual" : "auto", "ipv4.addresses", root.ipMethod === "manual" ? root.manualAddress : "", "ipv4.gateway", root.ipMethod === "manual" ? root.manualGateway : "", "ipv4.ignore-auto-dns", root.dnsMode === "custom" ? "yes" : "no", "ipv4.dns", root.dnsMode === "custom" ? root.normalizedDns() : ""];
        modProcess.running = true;
    }

    Component.onCompleted: if (wifiDevice)
        wifiDevice.scannerEnabled = true
    Component.onDestruction: if (wifiDevice)
        wifiDevice.scannerEnabled = false

    // Grabs focus (via forceActiveFocus() in openDetails()/activate()) only while a popup
    // is open, so Escape closes the popup instead of falling through to SettingsPanel's own
    // Keys.onEscapePressed (which closes the whole settings panel) - the event bubbles up
    // to that handler unaccepted whenever no popup is open, preserving that behavior.
    FocusScope {
        id: popupKeyScope

        anchors.fill: parent

        Keys.onEscapePressed: event => {
            if (root.pendingNetwork !== null || root.detailsNetwork !== null) {
                root.closeAllPopups();
                event.accepted = true;
            } else {
                event.accepted = false;
            }
        }
    }

    Process {
        id: deviceInfoProcess

        stdout: StdioCollector {
            onStreamFinished: {
                const data = root.parseNmcliTerse(text);
                root.detailsConnectionId = data["GENERAL.CONNECTION"] || "";
                const addr = Array.isArray(data["IP4.ADDRESS"]) ? data["IP4.ADDRESS"][0] : data["IP4.ADDRESS"];
                root.liveAddress = addr || "";
                root.liveGateway = data["IP4.GATEWAY"] || "";
                root.liveDns = Array.isArray(data["IP4.DNS"]) ? data["IP4.DNS"] : (data["IP4.DNS"] ? [data["IP4.DNS"]] : []);

                if (root.detailsConnectionId) {
                    connectionInfoProcess.command = ["nmcli", "-t", "-f", "ipv4.method,ipv4.addresses,ipv4.gateway,ipv4.dns,ipv4.ignore-auto-dns", "con", "show", root.detailsConnectionId];
                    connectionInfoProcess.running = true;
                    passwordProcess.command = ["nmcli", "-s", "-g", "802-11-wireless-security.psk", "connection", "show", root.detailsConnectionId];
                    passwordProcess.running = true;
                } else {
                    root.detailsBusy = false;
                }
            }
        }
    }

    Process {
        id: connectionInfoProcess

        stdout: StdioCollector {
            onStreamFinished: {
                const data = root.parseNmcliTerse(text);
                const method = (data["ipv4.method"] || "auto").trim();
                root.ipMethod = method === "manual" ? "manual" : "auto";

                if (root.ipMethod === "manual") {
                    root.manualAddress = (data["ipv4.addresses"] || "").split(",")[0] || root.liveAddress;
                    root.manualGateway = data["ipv4.gateway"] || root.liveGateway;
                } else {
                    root.manualAddress = root.liveAddress;
                    root.manualGateway = root.liveGateway;
                }

                root.dnsMode = (data["ipv4.ignore-auto-dns"] || "no").trim() === "yes" ? "custom" : "auto";
                root.manualDns = root.dnsMode === "custom" ? (data["ipv4.dns"] || "").split(",").join(", ") : root.liveDns.join(", ");
                root.detailsBusy = false;
            }
        }
    }

    Process {
        id: passwordProcess

        stdout: StdioCollector {
            onStreamFinished: root.wifiPassword = text.trim()
        }
    }

    Process {
        id: qrProcess

        onExited: exitCode => {
            if (exitCode === 0)
                root.qrVersion++;
        }
    }

    Process {
        id: modProcess

        stderr: StdioCollector {
            id: modErrCollector
        }

        onExited: exitCode => {
            if (exitCode !== 0) {
                root.applyError = true;
                root.applyStatus = "Failed: " + modErrCollector.text.trim();
                return;
            }
            upProcess.command = ["nmcli", "con", "up", root.detailsConnectionId];
            upProcess.running = true;
        }
    }

    Process {
        id: upProcess

        stderr: StdioCollector {
            id: upErrCollector
        }

        onExited: exitCode => {
            if (exitCode !== 0) {
                root.applyError = true;
                root.applyStatus = "Failed to reconnect: " + upErrCollector.text.trim();
            } else {
                root.applyError = false;
                root.applyStatus = "Applied";
                root.refreshDetails();
            }
        }
    }

    ColumnLayout {
        anchors.fill: parent
        spacing: Config.spacingSmall

        ListView {
            Layout.fillWidth: true
            Layout.fillHeight: true
            clip: true
            spacing: Config.spacingXSmall
            visible: root.wifiDevice !== null
            model: root.wifiDevice ? root.wifiDevice.networks : null

            delegate: SettingsRow {
                id: networkRow

                required property var modelData

                iconName: root.wifiIconName(modelData)
                iconFallback: "network-wireless-signal-good-symbolic"
                title: modelData.name
                subtitle: modelData.connected ? "Connected" : (modelData.known ? "Saved" : (modelData.security !== WifiSecurityType.Open ? "Secured" : ""))
                highlighted: modelData.connected

                onClicked: root.activate(modelData)

                IconImage {
                    visible: modelData.known
                    source: Quickshell.iconPath("edit-delete-symbolic", "edit-delete")
                    implicitSize: Config.iconSizeSmall

                    MouseArea {
                        anchors.fill: parent
                        cursorShape: Qt.PointingHandCursor
                        onClicked: modelData.forget()
                    }
                }
            }
        }

        Text {
            Layout.fillWidth: true
            visible: root.wifiDevice === null
            text: "No Wi-Fi device found"
            font.family: Config.fontFamily
            font.pixelSize: Config.fontSizeCaption
            color: Config.colSubtext
        }
    }

    // Password prompt, shown over the list in place of connecting straight away whenever
    // the chosen network is secured and not already known.
    Rectangle {
        anchors.fill: parent
        visible: root.pendingNetwork !== null
        color: Qt.rgba(0, 0, 0, Config.desktopWidgetScrimOpacity)

        MouseArea {
            anchors.fill: parent
            onClicked: root.closePopup()
        }
    }

    Rectangle {
        id: passwordCard

        anchors.centerIn: parent
        visible: root.pendingNetwork !== null
        width: Math.min(320, root.width - Config.spacingLarge * 2)
        implicitHeight: cardLayout.implicitHeight + Config.popupMargin * 2
        radius: Config.radiusLarge
        color: Qt.rgba(Config.colSurface.r, Config.colSurface.g, Config.colSurface.b, Config.surfaceOpacity)
        border.width: Config.borderWidth
        border.color: Config.colDivider

        MouseArea {
            // swallow clicks so the scrim behind doesn't close the popup
            anchors.fill: parent
        }

        ColumnLayout {
            id: cardLayout

            anchors.fill: parent
            anchors.margins: Config.popupMargin
            spacing: Config.spacingMedium

            RowLayout {
                Layout.fillWidth: true
                spacing: Config.spacingMedium

                IconImage {
                    source: root.pendingNetwork ? Quickshell.iconPath(root.wifiIconName(root.pendingNetwork), "network-wireless-signal-good-symbolic") : ""
                    implicitSize: Config.iconSizeMedium
                }

                ColumnLayout {
                    Layout.fillWidth: true
                    spacing: 0

                    Text {
                        Layout.fillWidth: true
                        elide: Text.ElideRight
                        text: root.pendingNetwork ? root.pendingNetwork.name : ""
                        font.family: Config.fontFamily
                        font.bold: true
                        font.pixelSize: Config.fontSizeBody
                        color: Config.colText
                    }

                    Text {
                        Layout.fillWidth: true
                        text: root.pendingNetwork ? "Secured \u00b7 Signal: " + root.signalLabel(root.pendingNetwork) : ""
                        font.family: Config.fontFamily
                        font.pixelSize: Config.fontSizeCaption
                        color: Config.colSubtext
                    }
                }
            }

            TextField {
                id: pskField

                Layout.fillWidth: true
                echoMode: TextInput.Password
                placeholderText: "Password"
                font.family: Config.fontFamily
                font.pixelSize: Config.fontSizeBody
                color: Config.colText
                placeholderTextColor: Config.colSubtext

                background: Rectangle {
                    radius: Config.radiusMedium
                    color: Config.colSurfaceVariant
                    border.width: Config.borderWidth
                    border.color: pskField.activeFocus ? Config.colBorderAccent : Config.colBorder
                }

                onAccepted: connectAction.connect()
            }

            RowLayout {
                Layout.alignment: Qt.AlignRight
                spacing: Config.spacingMedium

                PillButton {
                    text: "Cancel"
                    onClicked: root.closePopup()
                }

                PillButton {
                    id: connectAction

                    function connect() {
                        root.pendingNetwork.connectWithPsk(pskField.text);
                        root.closePopup();
                    }

                    text: "Connect"
                    bgColor: Config.colAccent
                    textColor: Config.colAccentText
                    borderColor: Config.colAccent
                    hoverBorderColor: Config.colAccentText

                    onClicked: connect()
                }
            }
        }
    }

    // Details/configuration popup for a connected network - IP/gateway/DNS (read from the
    // live lease) plus a DHCP/manual switch, GNOME-Settings style.
    Rectangle {
        anchors.fill: parent
        visible: root.detailsNetwork !== null
        color: Qt.rgba(0, 0, 0, Config.desktopWidgetScrimOpacity)

        MouseArea {
            anchors.fill: parent
            onClicked: root.closeDetails()
        }
    }

    Rectangle {
        id: detailsCard

        anchors.centerIn: parent
        visible: root.detailsNetwork !== null
        width: Math.min(420, root.width - Config.spacingLarge * 2)
        // Capped against the settings panel's own (fixed, modest) height too - this popup
        // has enough rows that it can otherwise grow taller than the panel and spill out its
        // top/bottom into whatever is behind it instead of staying inside its own card. Past
        // that cap, detailsFlick below scrolls instead of clipping content away silently.
        height: Math.min(detailsLayout.implicitHeight + Config.popupMargin * 2, root.height - Config.spacingLarge * 2)
        radius: Config.radiusLarge
        color: Qt.rgba(Config.colSurface.r, Config.colSurface.g, Config.colSurface.b, Config.surfaceOpacity)
        border.width: Config.borderWidth
        border.color: Config.colDivider

        MouseArea {
            // swallow clicks so the scrim behind doesn't close the popup
            anchors.fill: parent
        }

        Flickable {
            id: detailsFlick

            anchors.fill: parent
            anchors.margins: Config.popupMargin
            clip: true
            contentWidth: width
            contentHeight: detailsLayout.implicitHeight
            boundsBehavior: Flickable.StopAtBounds

            ScrollIndicator.vertical: ScrollIndicator {}

            ColumnLayout {
            id: detailsLayout

            width: detailsFlick.width
            spacing: Config.spacingMedium

            RowLayout {
                Layout.fillWidth: true
                spacing: Config.spacingMedium

                IconImage {
                    source: root.detailsNetwork ? Quickshell.iconPath(root.wifiIconName(root.detailsNetwork), "network-wireless-signal-good-symbolic") : ""
                    implicitSize: Config.iconSizeMedium
                }

                ColumnLayout {
                    Layout.fillWidth: true
                    spacing: 0

                    Text {
                        Layout.fillWidth: true
                        elide: Text.ElideRight
                        text: root.detailsNetwork ? root.detailsNetwork.name : ""
                        font.family: Config.fontFamily
                        font.bold: true
                        font.pixelSize: Config.fontSizeBody
                        color: Config.colText
                    }

                    Text {
                        Layout.fillWidth: true
                        text: root.detailsBusy ? "Loading\u2026" : "Connected"
                        font.family: Config.fontFamily
                        font.pixelSize: Config.fontSizeCaption
                        color: Config.colSubtext
                    }
                }
            }

            Divider {}

            DetailRow {
                label: "Security"
                value: root.detailsNetwork ? WifiSecurityType.toString(root.detailsNetwork.security) : ""
            }

            DetailRow {
                label: "Signal"
                value: root.detailsNetwork ? root.signalLabel(root.detailsNetwork) : ""
            }

            DetailRow {
                label: "Interface"
                value: root.wifiDevice ? root.wifiDevice.name : ""
            }

            DetailRow {
                label: "IPv4 Address"
                value: root.liveAddress.length > 0 ? root.liveAddress : "\u2014"
            }

            DetailRow {
                label: "Gateway"
                value: root.liveGateway.length > 0 ? root.liveGateway : "\u2014"
            }

            DetailRow {
                label: "DNS"
                value: root.liveDns.length > 0 ? root.liveDns.join(", ") : "\u2014"
            }

            DetailRow {
                label: "Password"
                value: root.wifiPassword.length === 0 ? "\u2014" : (root.showPassword ? root.wifiPassword : "\u2022\u2022\u2022\u2022\u2022\u2022\u2022\u2022")
            }

            RowLayout {
                Layout.alignment: Qt.AlignRight
                spacing: Config.spacingSmall

                PillButton {
                    visible: root.wifiPassword.length > 0
                    text: root.showPassword ? "Hide Password" : "Show Password"
                    onClicked: root.showPassword = !root.showPassword
                }

                PillButton {
                    text: root.showQr ? "Hide QR" : "Share via QR"
                    onClicked: root.toggleQr()
                }
            }

            Image {
                Layout.alignment: Qt.AlignHCenter
                Layout.preferredWidth: 160
                Layout.preferredHeight: 160
                visible: root.showQr
                cache: false
                fillMode: Image.PreserveAspectFit
                source: root.showQr ? "file://" + root.qrPath + "?v=" + root.qrVersion : ""
            }

            Divider {}

            ColumnLayout {
                Layout.fillWidth: true
                spacing: Config.spacingXSmall

                Text {
                    text: "IPv4 Method"
                    font.family: Config.fontFamily
                    font.pixelSize: Config.fontSizeCaption
                    color: Config.colSubtext
                }

                DropdownSelect {
                    options: [
                        {
                            label: "Automatic (DHCP)",
                            value: "auto"
                        },
                        {
                            label: "Manual",
                            value: "manual"
                        }
                    ]
                    selectedValue: root.ipMethod
                    onSelected: value => root.ipMethod = value
                }
            }

            LabeledField {
                visible: root.ipMethod === "manual"
                label: "Address (CIDR)"
                placeholderText: "192.168.1.50/24"
                text: root.manualAddress
                onTextChanged: root.manualAddress = text
            }

            LabeledField {
                visible: root.ipMethod === "manual"
                label: "Gateway"
                placeholderText: "192.168.1.1"
                text: root.manualGateway
                onTextChanged: root.manualGateway = text
            }

            Divider {}

            ColumnLayout {
                Layout.fillWidth: true
                spacing: Config.spacingXSmall

                Text {
                    text: "DNS"
                    font.family: Config.fontFamily
                    font.pixelSize: Config.fontSizeCaption
                    color: Config.colSubtext
                }

                DropdownSelect {
                    options: [
                        {
                            label: "Automatic",
                            value: "auto"
                        },
                        {
                            label: "Custom",
                            value: "custom"
                        }
                    ]
                    selectedValue: root.dnsMode
                    onSelected: value => root.dnsMode = value
                }
            }

            LabeledField {
                visible: root.dnsMode === "custom"
                label: "DNS servers (comma-separated)"
                placeholderText: "1.1.1.1, 8.8.8.8"
                text: root.manualDns
                onTextChanged: root.manualDns = text
            }

            Text {
                Layout.fillWidth: true
                visible: root.applyStatus.length > 0
                text: root.applyStatus
                wrapMode: Text.Wrap
                font.family: Config.fontFamily
                font.pixelSize: Config.fontSizeCaption
                color: root.applyError ? Config.colDanger : Config.colSubtext
            }

            RowLayout {
                Layout.fillWidth: true
                spacing: Config.spacingMedium

                PillButton {
                    text: "Forget"
                    bgColor: Config.colDanger
                    textColor: Config.colAccentText
                    borderColor: Config.colDanger
                    hoverBorderColor: Config.colAccentText
                    onClicked: {
                        root.detailsNetwork.forget();
                        root.closeDetails();
                    }
                }

                PillButton {
                    text: "Disconnect"
                    onClicked: {
                        root.detailsNetwork.disconnect();
                        root.closeDetails();
                    }
                }

                Item {
                    Layout.fillWidth: true
                }

                PillButton {
                    text: "Close"
                    onClicked: root.closeDetails()
                }

                PillButton {
                    text: "Apply"
                    bgColor: Config.colAccent
                    textColor: Config.colAccentText
                    borderColor: Config.colAccent
                    hoverBorderColor: Config.colAccentText
                    onClicked: root.apply()
                }
            }
            }
        }
    }
}
