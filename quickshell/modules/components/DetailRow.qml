import QtQuick
import QtQuick.Layouts
import qs

// A label/value row for read-only detail panels (network details, etc.).
RowLayout {
    id: root

    property alias label: labelText.text
    property alias value: valueText.text

    Layout.fillWidth: true
    spacing: Config.spacingMedium

    Text {
        id: labelText

        font.family: Config.fontFamily
        font.pixelSize: Config.fontSizeCaption
        color: Config.colSubtext
    }

    Text {
        id: valueText

        // Left-aligned rather than right: right-aligned elided text here (inside a
        // Flickable, inside a popup) rendered as if clipped a few characters in, even
        // though the row had plenty of width to spare - whatever the exact scene-graph
        // cause, left-aligned text immediately after the label is the pattern used
        // everywhere else in this app (SettingsRow's title/subtitle) and doesn't hit it.
        Layout.fillWidth: true
        Layout.minimumWidth: 0
        elide: Text.ElideRight
        font.family: Config.fontFamily
        font.pixelSize: Config.fontSizeCaption
        color: Config.colText
    }
}
