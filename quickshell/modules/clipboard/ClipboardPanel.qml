import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import qs
import qs.modules.components
import qs.modules.services

// Searchable clipboard history. Same surface pattern as Launcher.qml. Picking an entry puts it
// back on the clipboard, ready to paste.
Item {
    id: root

    property string query: ""
    property int selectedIndex: 0
    property bool confirmClear: false
    readonly property var filtered: {
        const q = root.query.trim().toLowerCase();
        return q ? ClipboardState.entries.filter(e => e.text.toLowerCase().includes(q)) : ClipboardState.entries;
    }

    function close() {
        ClipboardState.open = false;
    }

    function toggle() {
        const wasOpen = ClipboardState.open;
        PopupCoordinator.closeAll();
        if (wasOpen)
            return;
        root.query = "";
        root.selectedIndex = 0;
        root.confirmClear = false;
        ClipboardState.show();
    }

    function moveSelection(delta) {
        root.selectedIndex = Math.max(0, Math.min(root.selectedIndex + delta, root.filtered.length - 1));
    }

    function pick(index) {
        const entry = root.filtered[index];
        if (!entry)
            return;
        ClipboardState.copy(entry);
        root.close();
    }

    function removeAt(index) {
        const entry = root.filtered[index];
        if (!entry)
            return;
        ClipboardState.remove(entry);
        root.moveSelection(0);
    }

    onQueryChanged: root.selectedIndex = 0

    Connections {
        target: PopupCoordinator
        function onCloseAll() {
            root.close();
        }
    }

    IpcHandler {
        target: "clipboard"

        function toggle(): void {
            root.toggle();
        }
    }

    CloseDelay {
        id: closeDelay

        open: ClipboardState.open
        onActiveChanged: if (!active)
            ClipboardState.dropPreviews()
    }

    Loader {
        active: closeDelay.active

        sourceComponent: WlrLayershell {
            screen: ActiveOutput.screen
            layer: WlrLayer.Overlay
            namespace: "clipboard"
            color: "transparent"
            keyboardFocus: WlrKeyboardFocus.OnDemand

            anchors {
                top: true
                bottom: true
                left: true
                right: true
            }

            Component.onCompleted: Qt.callLater(() => searchField.forceActiveFocus())

            MouseArea {
                anchors.fill: parent
                onClicked: root.close()
            }

            Rectangle {
                anchors.centerIn: parent
                width: Config.launcherWidth
                height: Config.launcherHeight
                radius: Config.radiusLarge
                color: Qt.rgba(Config.colSurface.r, Config.colSurface.g, Config.colSurface.b, Config.surfaceOpacity)
                border.width: Config.borderWidth
                border.color: Config.colDivider
                opacity: ClipboardState.open ? 1 : 0
                scale: ClipboardState.open ? 1 : 0.96

                Behavior on opacity {
                    NumberAnimation {
                        duration: Config.animationDurationMs
                        easing.type: Easing.OutCubic
                    }
                }

                Behavior on scale {
                    NumberAnimation {
                        duration: Config.animationDurationMs
                        easing.type: Easing.OutCubic
                    }
                }

                MouseArea {
                    // swallow clicks so the background MouseArea doesn't close the panel
                    anchors.fill: parent
                }

                ColumnLayout {
                    anchors.fill: parent
                    anchors.margins: Config.popupMargin
                    spacing: Config.spacingMedium

                    TextField {
                        id: searchField

                        Layout.fillWidth: true
                        Layout.preferredHeight: Config.launcherSearchHeight
                        leftPadding: Config.spacingMedium
                        rightPadding: Config.spacingMedium
                        placeholderText: "Search clipboard…"
                        text: root.query
                        font.family: Config.fontFamily
                        font.pixelSize: Config.fontSizeBody
                        color: Config.colText
                        placeholderTextColor: Config.colSubtext
                        selectByMouse: true

                        onTextChanged: root.query = text
                        onAccepted: root.pick(root.selectedIndex)

                        Keys.onEscapePressed: root.close()
                        Keys.onDownPressed: root.moveSelection(1)
                        Keys.onUpPressed: root.moveSelection(-1)
                        // Still edits text normally unless there's nothing ahead of the cursor.
                        Keys.onDeletePressed: event => {
                            if (cursorPosition === text.length && selectedText.length === 0)
                                root.removeAt(root.selectedIndex);
                            else
                                event.accepted = false;
                        }

                        background: Rectangle {
                            radius: Config.radiusMedium
                            color: Config.colSurfaceVariant
                        }
                    }

                    ListView {
                        id: listView

                        Layout.fillWidth: true
                        Layout.fillHeight: true
                        clip: true
                        spacing: Config.spacingXSmall
                        boundsBehavior: Flickable.StopAtBounds
                        model: root.filtered
                        currentIndex: root.selectedIndex

                        ScrollIndicator.vertical: ScrollIndicator {}

                        delegate: ClipboardRow {
                            required property var modelData
                            required property int index

                            entry: modelData
                            selected: index === root.selectedIndex
                            onActivated: root.pick(index)
                            onRemoved: root.removeAt(index)
                        }

                        Text {
                            anchors.centerIn: parent
                            width: parent.width
                            visible: listView.count === 0
                            horizontalAlignment: Text.AlignHCenter
                            wrapMode: Text.Wrap
                            text: !ClipboardState.available ? "Clipboard history needs cliphist.\nsudo pacman -S cliphist" : root.query ? "No matches" : "Nothing copied yet"
                            font.family: Config.fontFamily
                            font.pixelSize: Config.fontSizeBody
                            color: Config.colSubtext
                        }
                    }

                    RowLayout {
                        Layout.fillWidth: true
                        visible: ClipboardState.entries.length > 0
                        spacing: Config.spacingMedium

                        Text {
                            Layout.fillWidth: true
                            elide: Text.ElideRight
                            text: root.confirmClear ? "Delete the whole history?" : "Enter to copy · Del to remove"
                            font.family: Config.fontFamily
                            font.pixelSize: Config.fontSizeCaption
                            color: Config.colSubtext
                        }

                        PillButton {
                            visible: root.confirmClear
                            text: "Cancel"
                            onClicked: root.confirmClear = false
                        }

                        PillButton {
                            text: "Clear all"
                            bgColor: root.confirmClear ? Config.colDanger : Config.colSurfaceVariant
                            onClicked: {
                                if (root.confirmClear)
                                    ClipboardState.clear();
                                root.confirmClear = !root.confirmClear;
                            }
                        }
                    }
                }
            }
        }
    }
}
