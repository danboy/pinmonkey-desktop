import QtQuick
import Quickshell
import Quickshell.Wayland
import qs
import qs.modules.components
import qs.modules.services

Variants {
    model: Quickshell.screens

    delegate: MaskedLayershell {
        id: toastWindow

        required property ShellScreen modelData
        readonly property bool wantOpen: NotificationToast.visible && NotificationToast.notification !== null

        layer: WlrLayer.Overlay
        screen: modelData
        color: "transparent"
        open: toastWindow.wantOpen
        exclusiveZone: 0

        implicitWidth: Config.popupWidth
        implicitHeight: content.implicitHeight + Config.popupMargin * 2

        anchors {
            top: true
            right: true
        }

        margins {
            top: Config.barHeight + Config.spacingMedium
            right: Config.spacingMedium
        }

        Rectangle {
            anchors.fill: parent
            radius: Config.radiusLarge
            color: Qt.rgba(Config.colSurface.r, Config.colSurface.g, Config.colSurface.b, Config.surfaceOpacity)
            border.width: Config.borderWidth
            border.color: Config.colBorderAccent
            opacity: toastWindow.wantOpen ? 1 : 0
            scale: toastWindow.wantOpen ? 1 : 0.96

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

            HoverHandler {
                enabled: toastWindow.wantOpen
                onHoveredChanged: NotificationToast.hovered = hovered
            }

            MouseArea {
                anchors.fill: parent
                enabled: toastWindow.wantOpen
                cursorShape: Qt.PointingHandCursor
                onClicked: Notifications.activate(NotificationToast.notification)
            }

            NotificationRow {
                id: content

                anchors.fill: parent
                anchors.margins: Config.popupMargin
                notification: NotificationToast.notification
                bodyWrapMode: Text.WordWrap
                bodyMaximumLineCount: 2
                onCloseClicked: NotificationToast.hide()
            }
        }
    }
}
