import QtQuick
import qs

// Small pill-shaped action button (label + hover state), the shape repeated across modal
// action rows (power menu confirm, network popups, ...) - factored out once a third modal
// needed it, to stop re-declaring the same Rectangle/Text/MouseArea trio.
Rectangle {
    id: root

    property string text
    property color bgColor: Config.colSurfaceVariant
    property color textColor: Config.colText
    property color borderColor: Config.colBorder
    property color hoverBorderColor: Config.colBorderAccent

    signal clicked

    implicitWidth: label.implicitWidth + Config.spacingLarge * 2
    implicitHeight: label.implicitHeight + Config.spacingSmall * 2
    radius: Config.radiusPill
    color: root.bgColor
    border.width: Config.borderWidth
    border.color: hover.hovered ? root.hoverBorderColor : root.borderColor

    HoverHandler {
        id: hover
    }

    Text {
        id: label

        anchors.centerIn: parent
        text: root.text
        font.family: Config.fontFamily
        font.pixelSize: Config.fontSizeCaption
        color: root.textColor
    }

    MouseArea {
        anchors.fill: parent
        cursorShape: Qt.PointingHandCursor
        onClicked: root.clicked()
    }
}
