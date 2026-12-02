import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import qs
import qs.modules.components
import qs.modules.services

Item {
    id: root

    readonly property var sections: [
        {
            id: "network",
            label: "Network"
        },
        {
            id: "bluetooth",
            label: "Bluetooth"
        },
        {
            id: "sound",
            label: "Sound"
        },
        {
            id: "notifications",
            label: "Notifications"
        },
        {
            id: "display",
            label: "Display"
        },
        {
            id: "datetime",
            label: "Date & Time"
        },
        {
            id: "input",
            label: "Keyboard & Mouse"
        },
        {
            id: "tablet",
            label: "Tablet"
        },
        {
            id: "lockscreen",
            label: "Lock Screen"
        },
        {
            id: "lockgrid",
            label: "Lock Screen Grid"
        },
        {
            id: "desktopwidgets",
            label: "Desktop Widgets"
        }
    ]

    function close() {
        SettingsState.open = false;
    }

    Connections {
        target: PopupCoordinator
        function onCloseAll() {
            root.close();
        }
    }

    IpcHandler {
        target: "settings"

        function show(tab: string): void {
            SettingsState.openOn(tab.length > 0 ? tab : "network");
        }

        function hide(): void {
            root.close();
        }
    }

    CloseDelay {
        id: closeDelay

        open: SettingsState.open
    }

    // Loader-gated so the layer-shell surface (and its on-demand keyboard focus) is fully
    // destroyed on close (after a brief tail for the close animation on `card` below) rather
    // than left mapped-but-hidden - see Launcher.qml for the same reasoning, and
    // PopupCoordinator for why that matters (e.g. while the lock screen is up).
    Loader {
        active: closeDelay.active

        sourceComponent: WlrLayershell {
            id: settingsSurface

            screen: Quickshell.screens[0]
            layer: WlrLayer.Overlay
            namespace: "settings"
            color: "transparent"
            keyboardFocus: WlrKeyboardFocus.OnDemand

            anchors {
                top: true
                bottom: true
                left: true
                right: true
            }

            Component.onCompleted: Qt.callLater(() => focusScope.forceActiveFocus())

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
                    id: card

                    anchors.centerIn: parent
                    width: Math.min(Config.settingsWidth, parent.width - Config.spacingLarge * 2)
                    height: Math.min(Config.settingsHeight, parent.height - Config.spacingLarge * 2)
                    radius: Config.radiusLarge
                    color: Qt.rgba(Config.colSurface.r, Config.colSurface.g, Config.colSurface.b, Config.surfaceOpacity)
                    border.width: Config.borderWidth
                    border.color: Config.colDivider
                    opacity: SettingsState.open ? 1 : 0
                    scale: SettingsState.open ? 1 : 0.96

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

                    RowLayout {
                        anchors.fill: parent
                        anchors.margins: Config.popupMargin
                        spacing: Config.spacingLarge

                        ColumnLayout {
                            Layout.preferredWidth: Config.settingsNavWidth
                            Layout.minimumWidth: Config.settingsNavWidth
                            Layout.maximumWidth: Config.settingsNavWidth
                            Layout.fillHeight: true
                            spacing: Config.spacingXSmall

                            Repeater {
                                model: root.sections

                                delegate: Rectangle {
                                    id: navButton

                                    required property var modelData
                                    readonly property bool active: SettingsState.tab === modelData.id

                                    Layout.fillWidth: true
                                    implicitHeight: Config.settingsTabHeight
                                    radius: Config.radiusMedium
                                    color: navButton.active ? Config.colAccent : "transparent"
                                    border.width: Config.borderWidth
                                    border.color: navButton.active ? Config.colBorderAccent : "transparent"

                                    Text {
                                        anchors.left: parent.left
                                        anchors.leftMargin: Config.spacingMedium
                                        anchors.verticalCenter: parent.verticalCenter
                                        text: navButton.modelData.label
                                        font.family: Config.fontFamily
                                        font.bold: navButton.active
                                        font.pixelSize: Config.fontSizeCaption
                                        color: navButton.active ? Config.colAccentText : Config.colText
                                    }

                                    MouseArea {
                                        anchors.fill: parent
                                        cursorShape: Qt.PointingHandCursor
                                        onClicked: SettingsState.tab = navButton.modelData.id
                                    }
                                }
                            }

                            Item {
                                Layout.fillHeight: true
                            }
                        }

                        Rectangle {
                            Layout.fillHeight: true
                            implicitWidth: Config.borderWidth
                            color: Config.colDivider
                        }

                        Item {
                            Layout.fillWidth: true
                            Layout.fillHeight: true

                            NetworkSettings {
                                anchors.fill: parent
                                visible: SettingsState.tab === "network"
                            }

                            BluetoothSettings {
                                anchors.fill: parent
                                visible: SettingsState.tab === "bluetooth"
                            }

                            SoundSettings {
                                anchors.fill: parent
                                visible: SettingsState.tab === "sound"
                            }

                            NotificationSettings {
                                anchors.fill: parent
                                visible: SettingsState.tab === "notifications"
                            }

                            // Taller than the card, so it scrolls - otherwise the orientation row
                            // (last) spills past the card's bottom edge and, at high scales, off-screen.
                            Flickable {
                                id: displayFlick

                                anchors.fill: parent
                                visible: SettingsState.tab === "display"
                                clip: true
                                contentWidth: width
                                contentHeight: displaySettings.height
                                boundsBehavior: Flickable.StopAtBounds

                                ScrollIndicator.vertical: ScrollIndicator {}

                                DisplaySettings {
                                    id: displaySettings

                                    width: displayFlick.width
                                    height: Math.max(implicitHeight, displayFlick.height)
                                }
                            }

                            DateTimeSettings {
                                anchors.fill: parent
                                visible: SettingsState.tab === "datetime"
                            }

                            InputSettings {
                                anchors.fill: parent
                                visible: SettingsState.tab === "input"
                            }

                            TabletSettings {
                                anchors.fill: parent
                                visible: SettingsState.tab === "tablet"
                            }

                            LockScreenSettings {
                                anchors.fill: parent
                                visible: SettingsState.tab === "lockscreen"
                            }

                            LockGridSettings {
                                anchors.fill: parent
                                visible: SettingsState.tab === "lockgrid"
                            }

                            DesktopWidgetSettings {
                                anchors.fill: parent
                                visible: SettingsState.tab === "desktopwidgets"
                            }
                        }
                    }
                }
            }
        }
    }
}
