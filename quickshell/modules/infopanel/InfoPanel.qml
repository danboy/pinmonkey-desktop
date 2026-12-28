import QtQuick
import QtQuick.Layouts
import Quickshell
import qs
import qs.modules.components
import qs.modules.services
import qs.modules.widgets

Rectangle {
    id: root

    readonly property alias popupOpen: popup.open
    readonly property alias popupHeight: popup.implicitHeight
    // Opened with a keybind rather than a click - see the catcher in Panel.qml.
    property bool openedByKey: false

    function close() {
        popup.open = false;
    }


    SystemClock {
        id: clock

        precision: SystemClock.Minutes
    }

    color: Config.colSurfaceVariant
    implicitHeight: Config.pillHeight
    implicitWidth: clockRow.implicitWidth + Config.pillPaddingHorizontal
    radius: Config.radiusPill
    border.width: Config.borderWidth
    border.color: Config.colBorder

    RowLayout {
        id: clockRow

        anchors.centerIn: parent
        spacing: Config.spacingSmall

        Text {
            text: Qt.formatDateTime(clock.date, (ShellSettings.use24HourClock ? "HH:mm" : "h:mm AP") + " · ddd, MMM d")
            font.family: Config.fontFamily
            font.bold: true
            font.pixelSize: Config.fontSizeCaption
            color: Config.colText
        }

        // Something is waiting in the notification list.
        Rectangle {
            visible: Notifications.trackedNotifications.values.length > 0
            implicitWidth: Config.sliderTrackHeight
            implicitHeight: Config.sliderTrackHeight
            radius: Config.radiusSmall
            color: Config.colAccent
        }
    }

    Connections {
        target: InfoPanelState
        function onToggleRequested() {
            if (root.QsWindow.window?.screen !== ActiveOutput.screen)
                return;
            const wasOpen = popup.open;
            PopupCoordinator.closeAll();
            root.openedByKey = !wasOpen;
            popup.open = !wasOpen;
        }
    }

    MouseArea {
        anchors.fill: parent
        onClicked: popup.open = !popup.open
    }

    AnchoredPopup {
        id: popup

        anchorItem: root
        implicitWidth: Config.infoPanelWidth
        minimumContentHeight: Config.infoPanelHeight
        onOpenChanged: {
            NotificationToast.suppressed = open;
            if (!open)
                root.openedByKey = false;
        }

        Connections {
            target: PopupCoordinator
            function onCloseAll() {
                popup.open = false;
            }
        }

        RowLayout {
            Layout.fillWidth: true
            Layout.fillHeight: true
            spacing: Config.spacingLarge

            ColumnLayout {
                Layout.preferredWidth: Config.infoPanelLeftColumnWidth
                Layout.fillHeight: true
                spacing: Config.spacingSmall

                WeatherWidget {
                    size: "small"
                }

                Item {
                    Layout.fillHeight: true
                }

                Divider {}

                Item {
                    Layout.fillHeight: true
                }

                CalendarWidget {
                    size: "small"
                }
            }

            Rectangle {
                Layout.fillHeight: true
                implicitWidth: Config.borderWidth
                color: Config.colDivider
            }

            NotificationsWidget {
                size: "small"
                Layout.preferredWidth: Config.popupWidth
                Layout.alignment: Qt.AlignTop
            }
        }
    }
}
