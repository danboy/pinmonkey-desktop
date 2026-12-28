import QtQuick
import QtQuick.Layouts
import QtQuick.Controls
import qs

// A label above a themed TextField, for editable settings forms (network details, etc.).
ColumnLayout {
    id: root

    property alias label: labelText.text
    property alias text: field.text
    property alias placeholderText: field.placeholderText

    Layout.fillWidth: true
    spacing: Config.spacingXSmall

    Text {
        id: labelText

        Layout.fillWidth: true
        elide: Text.ElideRight
        font.family: Config.fontFamily
        font.pixelSize: Config.fontSizeCaption
        color: Config.colSubtext
    }

    TextField {
        id: field

        Layout.fillWidth: true
        font.family: Config.fontFamily
        font.pixelSize: Config.fontSizeBody
        padding: Config.spacingSmall
        leftPadding: Config.spacingMedium
        rightPadding: Config.spacingMedium
        color: Config.colText
        placeholderTextColor: Config.colSubtext

        background: Rectangle {
            radius: Config.radiusMedium
            color: Config.colSurfaceVariant
            border.width: Config.borderWidth
            border.color: field.activeFocus ? Config.colBorderAccent : Config.colBorder
        }
    }
}
