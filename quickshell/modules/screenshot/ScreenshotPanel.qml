import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import Quickshell.Widgets
import qs
import qs.modules.components
import qs.modules.services

Item {
    id: root

    property string mode: "screenshot"
    property string screenshotMode: "screen"
    property bool showPointer: true
    property int delaySeconds: 0
    property bool recordAudio: false

    readonly property string screenshotDir: Quickshell.env("HOME") + "/Pictures/Screenshots"

    function close() {
        ScreenshotState.open = false;
        root.selectionActive = false;
    }

    Connections {
        target: PopupCoordinator
        function onCloseAll() {
            root.close();
        }
    }

    IpcHandler {
        target: "screenshot"

        function show(): void {
            root.requestPanel();
        }

        function hide(): void {
            root.close();
        }

        function screen(): void {
            root.captureNiri(["niri", "msg", "action", "screenshot-screen"]);
        }

        function window(): void {
            root.captureNiri(["niri", "msg", "action", "screenshot-window"]);
        }

        function selection(): void {
            root.startSelection();
        }
    }

    // icon: "" uses the captured file itself as the notification thumbnail (screenshots);
    // a themed icon name otherwise (recordings have no still frame to preview).
    function notifyFile(dir, label, icon, mentionClipboard) {
        lsProcess.command = ["sh", "-c", `ls -t ${JSON.stringify(dir)} | head -1`];
        lsProcess.label = label;
        lsProcess.dir = dir;
        lsProcess.icon = icon;
        lsProcess.mentionClipboard = mentionClipboard;
        lsProcess.running = true;
    }

    Process {
        id: lsProcess

        property string label: ""
        property string dir: ""
        property string icon: ""
        property bool mentionClipboard: false

        stdout: StdioCollector {
            onStreamFinished: {
                const name = text.trim();
                if (name.length === 0)
                    return;
                const path = `${lsProcess.dir}/${name}`;
                const body = lsProcess.mentionClipboard ? `${name} • Copied to clipboard` : name;
                // The icon is the captured file itself when thumbnailable, giving a GNOME-style
                // preview in the toast instead of a generic icon.
                notifyProcess.command = ["notify-send", "-i", lsProcess.icon.length > 0 ? lsProcess.icon : path, lsProcess.label, body];
                notifyProcess.running = true;
            }
        }
    }

    Process {
        id: notifyProcess
    }

    Process {
        id: captureProcess
    }

    Process {
        id: clipboardProcess
    }

    // Handles SelectionCapture's `captured` signal - kept here rather than inside that
    // component because this Item is never destroyed, while SelectionCapture is torn down
    // right after confirm(). Running wl-copy from a Process that outlives the capture UI
    // gives it time to actually fork to the background before anything can kill it; doing
    // it from inside SelectionCapture raced that fork and sometimes lost the clipboard copy.
    function copySelectionToClipboard(path) {
        clipboardProcess.command = ["sh", "-c", `wl-copy --type image/png < ${JSON.stringify(path)}`];
        clipboardProcess.running = true;
        notifyProcess.command = ["notify-send", "-i", path, "Screenshot captured", "Copied to clipboard"];
        notifyProcess.running = true;
    }

    property bool flashActive: false

    Timer {
        id: flashOffTimer

        interval: 180
        onTriggered: root.flashActive = false
    }

    function flash() {
        root.flashActive = true;
        flashOffTimer.restart();
    }

    // Screen/Window capture is synchronous (niri saves+copies immediately), so they get a
    // shutter flash and a post-capture notification. Selection opens niri's own interactive
    // overlay and returns right away while the user is still picking, so there's no reliable
    // "done" moment to hook either one to - flashOnCapture covers that distinction.
    function captureNiri(command, flashOnCapture) {
        root.close();
        // Closing the panel doesn't unmap the Wayland surface instantly - the compositor
        // needs a moment to actually repaint without it. Running the capture in the same
        // tick grabbed a frame with the panel still on screen, baking it into the
        // screenshot. A short delay gives the unmap time to land first.
        captureTimer.pendingCommand = command;
        captureTimer.pendingFlash = flashOnCapture !== false;
        captureTimer.start();
    }

    Timer {
        id: captureTimer

        property var pendingCommand: null
        property bool pendingFlash: true
        interval: 120
        repeat: false
        onTriggered: {
            if (captureTimer.pendingFlash)
                root.flash();
            captureProcess.command = pendingCommand;
            captureProcess.running = true;
            if (captureTimer.pendingFlash)
                notifyTimer.start();
        }
    }

    Timer {
        id: notifyTimer

        interval: 600
        onTriggered: root.notifyFile(root.screenshotDir, "Screenshot captured", "", true)
    }

    property bool selectionActive: false

    // Track the Wayland surfaces' *actual* lifecycle, not just our intent to show them.
    // ScreenshotState.open/selectionActive flip the instant something asks to close (e.g.
    // Escape), but the underlying WlrLayershell is destroyed asynchronously by its Loader -
    // there's a real gap where the old surface is still alive after the intent flag already
    // reads false. Gating reopen on the intent flags (the previous approach) missed exactly
    // that gap: close-then-immediately-reopen (Escape then re-trigger, or confirm() then
    // re-trigger) skipped the wait entirely and could map a new layer-shell surface while the
    // old one was still mid-destroy. That overlap has been observed to crash quickshell
    // outright (confirmed via its own crash reports: SIGSEGV inside Wayland dispatch). These
    // *SurfaceAlive flags only go false once Component.onDestruction actually fires, so they
    // cover that gap regardless of which direction (open->close or close->reopen) raced it.
    property bool panelSurfaceAlive: false
    property bool selectionSurfaceAlive: false
    property string pendingReopen: "" // "", "panel", "selection"

    signal panelSurfaceDestroyed()
    signal selectionSurfaceDestroyed()

    onPanelSurfaceDestroyed: {
        root.panelSurfaceAlive = false;
        root.maybeReopenPending();
    }
    onSelectionSurfaceDestroyed: {
        root.selectionSurfaceAlive = false;
        root.maybeReopenPending();
    }

    function maybeReopenPending() {
        if (root.panelSurfaceAlive || root.selectionSurfaceAlive)
            return;
        const pending = root.pendingReopen;
        root.pendingReopen = "";
        if (pending === "selection")
            selectionOpenTimer.restart();
        else if (pending === "panel")
            root.openPanelNow();
    }

    function openPanelNow() {
        ScreenshotState.open = true;
        root.panelSurfaceAlive = true;
    }

    // Opens the config panel (screenshot/recording picker). If any previous overlay surface
    // (panel or selection) is still alive, queue it and wait for the real destroy signal -
    // see the *SurfaceAlive comment above for why that can't just check the intent flags.
    function requestPanel() {
        if (root.panelSurfaceAlive || root.selectionSurfaceAlive) {
            root.pendingReopen = "panel";
            root.close();
        } else {
            root.openPanelNow();
        }
    }

    // Our own selection UI (SelectionCapture.qml), not niri's native one - see that file for
    // why. Same queue-and-wait as requestPanel above.
    function startSelection() {
        if (root.panelSurfaceAlive || root.selectionSurfaceAlive) {
            root.pendingReopen = "selection";
            root.close();
        } else {
            selectionOpenTimer.restart();
        }
    }

    Timer {
        id: selectionOpenTimer

        interval: 120
        repeat: false
        onTriggered: {
            root.selectionActive = true;
            root.selectionSurfaceAlive = true;
        }
    }

    function takeScreenshot(action) {
        const run = () => {
            if (action === "screen")
                root.captureNiri(["niri", "msg", "action", "screenshot-screen", "--show-pointer", root.showPointer ? "true" : "false"]);
            else if (action === "window")
                root.captureNiri(["niri", "msg", "action", "screenshot-window"]);
            else
                root.startSelection();
        };
        if (root.delaySeconds > 0) {
            root.close();
            delayTimer.triggeredAction = run;
            delayTimer.interval = root.delaySeconds * 1000;
            delayTimer.start();
        } else {
            run();
        }
    }

    Timer {
        id: delayTimer

        property var triggeredAction: null
        repeat: false
        onTriggered: if (triggeredAction)
            triggeredAction()
    }

    function toggleRecording() {
        if (Recording.active) {
            Recording.stop();
            root.close();
            recordingStopTimer.start();
        } else {
            Recording.start(root.recordAudio);
            root.close();
        }
    }

    Timer {
        id: recordingStopTimer

        interval: 500
        onTriggered: root.notifyFile(Quickshell.env("HOME") + "/Videos/Screencasts", "Recording saved", "video-x-generic", false)
    }

    // Loader-gated so the layer-shell surface (and its on-demand keyboard focus) is fully
    // destroyed on close rather than left mapped-but-hidden - see Launcher.qml for the same
    // reasoning.
    Loader {
        // ActiveOutput.screen can be briefly null around a monitor hotplug/output
        // reconfiguration - mapping a layer-shell surface with no screen at all is another
        // way to crash quickshell, so hold off until it resolves.
        active: ScreenshotState.open && ActiveOutput.screen !== null

        sourceComponent: WlrLayershell {
            // The active monitor, not just "whichever niri enumerated first" - see
            // ActiveOutput.qml. Quickshell.screens[0] pinned this panel to the first
            // monitor regardless of which one the user was actually on.
            screen: ActiveOutput.screen
            layer: WlrLayer.Overlay
            namespace: "screenshot"
            color: "transparent"
            keyboardFocus: WlrKeyboardFocus.OnDemand
            // See SelectionCapture.qml's exclusiveZone for why this is needed: without it
            // niri shrinks this surface below the top bar's reserved strip instead of
            // actually covering the full output.
            exclusiveZone: -1

            Component.onDestruction: root.panelSurfaceDestroyed()

            anchors {
                top: true
                bottom: true
                left: true
                right: true
            }

            FocusScope {
                id: focusScope

                anchors.fill: parent
                focus: true

                Keys.onEscapePressed: root.close()

                MouseArea {
                    anchors.fill: parent
                    onClicked: root.close()
                }

                Rectangle {
                    anchors.centerIn: parent
                    width: Config.screenshotWidth
                    implicitHeight: content.implicitHeight + Config.popupMargin * 2
                    radius: Config.radiusLarge
                    color: Qt.rgba(Config.colSurface.r, Config.colSurface.g, Config.colSurface.b, Config.surfaceOpacity)
                    border.width: Config.borderWidth
                    border.color: Config.colDivider

                    MouseArea {
                        // swallow clicks so the background MouseArea doesn't close the panel
                        anchors.fill: parent
                    }

                    ColumnLayout {
                        id: content

                        anchors.fill: parent
                        anchors.margins: Config.popupMargin
                        spacing: Config.spacingLarge

                        RowLayout {
                            Layout.fillWidth: true
                            spacing: Config.spacingSmall

                            Repeater {
                                model: [
                                    {
                                        id: "screenshot",
                                        label: "Screenshot",
                                        icon: "camera-photo-symbolic"
                                    },
                                    {
                                        id: "recording",
                                        label: "Recording",
                                        icon: "camera-video-symbolic"
                                    }
                                ]

                                delegate: Rectangle {
                                    id: modeTab

                                    required property var modelData
                                    readonly property bool active: root.mode === modelData.id

                                    Layout.fillWidth: true
                                    implicitHeight: Config.settingsTabHeight
                                    radius: Config.radiusMedium
                                    color: modeTab.active ? Config.colAccent : Config.colSurfaceVariant
                                    border.width: Config.borderWidth
                                    border.color: modeTab.active ? Config.colBorderAccent : Config.colBorder

                                    RowLayout {
                                        anchors.centerIn: parent
                                        spacing: Config.spacingSmall

                                        IconImage {
                                            source: Quickshell.iconPath(modeTab.modelData.icon)
                                            implicitSize: Config.iconSizeSmall
                                        }

                                        Text {
                                            text: modeTab.modelData.label
                                            font.family: Config.fontFamily
                                            font.bold: modeTab.active
                                            font.pixelSize: Config.fontSizeCaption
                                            color: modeTab.active ? Config.colAccentText : Config.colText
                                        }
                                    }

                                    MouseArea {
                                        anchors.fill: parent
                                        cursorShape: Qt.PointingHandCursor
                                        onClicked: root.mode = modeTab.modelData.id
                                    }
                                }
                            }
                        }

                        // --- Screenshot mode ---
                        ColumnLayout {
                            Layout.fillWidth: true
                            visible: root.mode === "screenshot"
                            spacing: Config.spacingLarge

                            RowLayout {
                                Layout.fillWidth: true
                                spacing: Config.spacingSmall

                                Repeater {
                                    model: [
                                        {
                                            id: "screen",
                                            label: "Screen",
                                            icon: "computer-symbolic"
                                        },
                                        {
                                            id: "window",
                                            label: "Window",
                                            icon: "window-new-symbolic"
                                        },
                                        {
                                            id: "selection",
                                            label: "Selection",
                                            icon: "selection-symbolic"
                                        }
                                    ]

                                    delegate: Rectangle {
                                        id: captureMode

                                        required property var modelData
                                        readonly property bool active: root.screenshotMode === modelData.id

                                        Layout.fillWidth: true
                                        implicitHeight: Config.screenshotModeButtonHeight
                                        radius: Config.radiusMedium
                                        color: captureMode.active ? Config.colAccent : Config.colSurfaceVariant
                                        border.width: Config.borderWidth
                                        border.color: captureMode.active ? Config.colBorderAccent : Config.colBorder

                                        ColumnLayout {
                                            anchors.centerIn: parent
                                            spacing: Config.spacingXSmall

                                            IconImage {
                                                Layout.alignment: Qt.AlignHCenter
                                                source: Quickshell.iconPath(captureMode.modelData.icon)
                                                implicitSize: Config.iconSizeMedium
                                            }

                                            Text {
                                                Layout.alignment: Qt.AlignHCenter
                                                text: captureMode.modelData.label
                                                font.family: Config.fontFamily
                                                font.bold: captureMode.active
                                                font.pixelSize: Config.fontSizeCaption
                                                color: captureMode.active ? Config.colAccentText : Config.colText
                                            }
                                        }

                                        MouseArea {
                                            anchors.fill: parent
                                            cursorShape: Qt.PointingHandCursor
                                            onClicked: {
                                                root.screenshotMode = captureMode.modelData.id;
                                                root.takeScreenshot(captureMode.modelData.id);
                                            }
                                        }
                                    }
                                }
                            }

                            QuickToggleTile {
                                iconName: "input-mouse-symbolic"
                                on: root.showPointer
                                title: "Show pointer"
                                subtitle: on ? "On" : "Off"
                                onToggled: root.showPointer = !root.showPointer
                            }

                            RowLayout {
                                Layout.fillWidth: true
                                spacing: Config.spacingSmall

                                IconImage {
                                    source: Quickshell.iconPath("alarm-symbolic")
                                    implicitSize: Config.iconSizeSmall
                                }

                                Text {
                                    text: "Delay"
                                    font.family: Config.fontFamily
                                    font.pixelSize: Config.fontSizeCaption
                                    color: Config.colSubtext
                                }

                                Item {
                                    Layout.fillWidth: true
                                }

                                Repeater {
                                    model: [0, 3, 5, 10]

                                    delegate: Text {
                                        required property int modelData

                                        text: modelData === 0 ? "Off" : modelData + "s"
                                        font.family: Config.fontFamily
                                        font.bold: root.delaySeconds === modelData
                                        font.pixelSize: Config.fontSizeCaption
                                        color: root.delaySeconds === modelData ? Config.colAccent : Config.colSubtext

                                        MouseArea {
                                            anchors.fill: parent
                                            cursorShape: Qt.PointingHandCursor
                                            onClicked: root.delaySeconds = parent.modelData
                                        }
                                    }
                                }
                            }
                        }

                        // --- Recording mode ---
                        ColumnLayout {
                            Layout.fillWidth: true
                            visible: root.mode === "recording"
                            spacing: Config.spacingLarge

                            QuickToggleTile {
                                iconName: "audio-input-microphone-symbolic"
                                on: root.recordAudio
                                title: "Record audio"
                                subtitle: on ? "On" : "Off"
                                onToggled: root.recordAudio = !root.recordAudio
                            }

                            Text {
                                Layout.fillWidth: true
                                wrapMode: Text.WordWrap
                                visible: Recording.active
                                text: "Recording… " + Math.floor(Recording.elapsedSeconds / 60) + ":" + String(Recording.elapsedSeconds % 60).padStart(2, "0")
                                font.family: Config.fontFamily
                                font.pixelSize: Config.fontSizeCaption
                                color: Config.colDanger
                            }
                        }

                        // Screenshot mode has no button of its own - clicking a capture-type
                        // tile above (Screen/Window/Selection) fires the capture immediately,
                        // same as GNOME's screenshot UI.
                        Rectangle {
                            Layout.fillWidth: true
                            implicitHeight: Config.screenshotCaptureButtonHeight
                            radius: Config.radiusMedium
                            color: Config.colAccent
                            visible: root.mode === "recording" && !Recording.active

                            Text {
                                anchors.centerIn: parent
                                text: "Start Recording"
                                font.family: Config.fontFamily
                                font.bold: true
                                font.pixelSize: Config.fontSizeBody
                                color: Config.colAccentText
                            }

                            MouseArea {
                                anchors.fill: parent
                                cursorShape: Qt.PointingHandCursor
                                onClicked: root.toggleRecording()
                            }
                        }

                        Rectangle {
                            Layout.fillWidth: true
                            implicitHeight: Config.screenshotCaptureButtonHeight
                            radius: Config.radiusMedium
                            color: Config.colDanger
                            visible: root.mode === "recording" && Recording.active

                            Text {
                                anchors.centerIn: parent
                                text: "Stop Recording"
                                font.family: Config.fontFamily
                                font.bold: true
                                font.pixelSize: Config.fontSizeBody
                                color: Config.colAccentText
                            }

                            MouseArea {
                                anchors.fill: parent
                                cursorShape: Qt.PointingHandCursor
                                onClicked: root.toggleRecording()
                            }
                        }
                    }
                }
            }
        }
    }

    // GNOME-style shutter flash on capture. Click-through (empty mask) since it's purely
    // visual and must not eat input on the screen it briefly covers.
    Loader {
        active: root.flashActive && ActiveOutput.screen !== null

        sourceComponent: WlrLayershell {
            // Flash on the monitor being captured, not always the first-enumerated one.
            screen: ActiveOutput.screen
            layer: WlrLayer.Overlay
            namespace: "screenshot-flash"
            color: "transparent"
            exclusiveZone: -1
            mask: Region {}

            anchors {
                top: true
                bottom: true
                left: true
                right: true
            }

            Rectangle {
                anchors.fill: parent
                color: "white"
                opacity: root.flashActive ? 0.85 : 0

                Behavior on opacity {
                    NumberAnimation {
                        duration: 180
                        easing.type: Easing.OutQuad
                    }
                }
            }
        }
    }

    Loader {
        active: root.selectionActive && ActiveOutput.screen !== null

        sourceComponent: SelectionCapture {
            onClosed: root.selectionActive = false
            onReallyDestroyed: root.selectionSurfaceDestroyed()
            onCaptured: path => root.copySelectionToClipboard(path)
        }
    }
}
