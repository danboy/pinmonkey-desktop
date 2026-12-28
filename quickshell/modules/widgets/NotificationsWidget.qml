import QtQuick
import QtQuick.Layouts
import qs
import qs.modules.components
import qs.modules.services

// No title: the header here is a RowLayout (title + "Clear all"), not the plain-string
// title WidgetLayout renders - see WeatherWidget etc. for the common case.
WidgetLayout {
    id: root

    RowLayout {
        Layout.fillWidth: true

        Text {
            Layout.fillWidth: true
            elide: Text.ElideRight
            text: "Notifications"
            font.family: Config.fontFamily
            font.bold: true
            font.pixelSize: root.titleFontSize
            color: Config.colText
        }

        Text {
            visible: Notifications.trackedNotifications.values.length > 0
            text: "Clear all"
            font.family: Config.fontFamily
            font.pixelSize: root.captionFontSize
            color: Config.colAccent

            MouseArea {
                anchors.fill: parent
                cursorShape: Qt.PointingHandCursor
                onClicked: Notifications.clearAll()
            }
        }
    }

    Text {
        Layout.fillWidth: true
        visible: Notifications.trackedNotifications.values.length === 0
        text: "No notifications"
        font.family: Config.fontFamily
        font.pixelSize: root.captionFontSize
        color: Config.colSubtext
    }

    ListView {
        id: list

        Layout.fillWidth: true
        Layout.preferredHeight: Math.min(list.contentHeight, Config.notificationsListMaxHeight)
        clip: true
        spacing: Config.spacingSmall
        boundsBehavior: Flickable.StopAtBounds
        model: Notifications.trackedNotifications

        delegate: Rectangle {
            id: entry

            required property var modelData
            readonly property bool interactive: root.size === "small"

            width: list.width
            implicitHeight: Math.max(Config.notificationRowHeight, row.implicitHeight + Config.spacingSmall * 2)
            radius: Config.radiusSmall
            color: Config.colSurfaceVariant
            border.width: Config.borderWidth
            border.color: entryHover.hovered && entry.interactive ? Config.colBorderAccent : Config.colBorder

            HoverHandler {
                id: entryHover
            }

            MouseArea {
                anchors.fill: parent
                enabled: entry.interactive
                cursorShape: Qt.PointingHandCursor
                onClicked: Notifications.activate(entry.modelData)
            }

            NotificationRow {
                id: row

                anchors.fill: parent
                anchors.margins: Config.spacingSmall
                notification: modelData
                // "large" means this widget owns a standing, always-visible box (desktop
                // overlay or lock screen) rather than sitting in the info panel's list,
                // which only shows up when deliberately opened - see WidgetLayout.qml.
                obscureDetails: root.size === "large"
                interactive: entry.interactive
                onCloseClicked: modelData.dismiss()
            }
        }
    }

    // Soaks up leftover height when the box is resized taller than the content needs,
    // so content stays pinned to the top instead of ColumnLayout spreading it out.
    Item {
        Layout.fillHeight: true
    }
}
