import QtQuick
import QtQuick.Layouts
import qs
import qs.modules.components
import qs.modules.services

ColumnLayout {
    id: root

    spacing: Config.spacingSmall

    QuickToggleTile {
        iconName: "notifications-disabled-symbolic"
        iconFallback: "notification-disabled-symbolic"
        on: ShellSettings.notificationsDndEnabled
        title: "Do Not Disturb"
        subtitle: on ? "New notifications are hidden" : "Off"
        onToggled: ShellSettings.notificationsDndEnabled = !ShellSettings.notificationsDndEnabled
    }

    Divider {}

    Text {
        Layout.fillWidth: true
        wrapMode: Text.WordWrap
        text: "New notifications pop up under the bar, then stay in the list behind the clock until dismissed. Click one to jump to the app that sent it. Critical notifications stay on screen until you deal with them. Do Not Disturb discards new notifications entirely, without telling the sending app."
        font.family: Config.fontFamily
        font.pixelSize: Config.fontSizeCaption
        color: Config.colSubtext
    }

    Item {
        Layout.fillHeight: true
    }
}
