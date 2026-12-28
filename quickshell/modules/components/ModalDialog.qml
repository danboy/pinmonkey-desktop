import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import Quickshell
import Quickshell.Widgets
import qs

// Themed modal dialog: icon/title header, scrolling body, pinned footer. A real Popup in the
// window's overlay layer rather than an Item inside the calling settings page, so it's sized
// against the whole screen instead of being squeezed into (and clipped by) that page. Escape
// and clicks outside are handled by Popup itself.
//
// Drive `shown` from state and clear that state in `onDismissed`.
Popup {
    id: root

    property bool shown: false
    property string iconName: ""
    property string iconFallback: iconName
    property string title: ""
    property string subtitle: ""
    property int preferredWidth: 420
    default property alias body: bodyLayout.data
    property alias footer: footerLayout.data

    signal dismissed

    readonly property real availableScreenWidth: root.parent ? root.parent.width : 0
    readonly property real availableScreenHeight: root.parent ? root.parent.height : 0

    parent: Overlay.overlay
    width: Math.min(root.preferredWidth, root.availableScreenWidth - Config.spacingXLarge * 2)
    height: Math.min(frame.implicitHeight + root.padding * 2, root.availableScreenHeight - Config.spacingXLarge * 2)
    x: Math.round((root.availableScreenWidth - width) / 2)
    y: Math.round((root.availableScreenHeight - height) / 2)
    padding: Config.popupMargin
    modal: true
    focus: true
    closePolicy: Popup.CloseOnEscape | Popup.CloseOnPressOutside

    onShownChanged: root.shown ? root.open() : root.close()
    onClosed: if (root.shown)
        root.dismissed()

    enter: Transition {
        NumberAnimation {
            property: "opacity"
            from: 0
            to: 1
            duration: Config.animationDurationMs
            easing.type: Easing.OutCubic
        }
    }
    // Instant: the state behind the dialog is already cleared by now, so a fade-out would
    // show it emptying itself.
    exit: Transition {}

    Overlay.modal: Rectangle {
        color: Qt.rgba(0, 0, 0, 0.45)
    }

    // Opaque, unlike the panels: this sits on top of another page's text.
    background: Rectangle {
        radius: Config.radiusLarge
        color: Config.colSurface
        border.width: Config.borderWidth
        border.color: Config.colBorderAccent
    }

    contentItem: ColumnLayout {
        id: frame

        spacing: Config.spacingMedium

        RowLayout {
            Layout.fillWidth: true
            Layout.fillHeight: false
            spacing: Config.spacingMedium

            IconImage {
                visible: root.iconName.length > 0
                source: root.iconName.length > 0 ? Quickshell.iconPath(root.iconName, root.iconFallback) : ""
                implicitSize: Config.iconSizeMedium
            }

            ColumnLayout {
                Layout.fillWidth: true
                spacing: 0

                Text {
                    Layout.fillWidth: true
                    elide: Text.ElideRight
                    text: root.title
                    textFormat: Text.PlainText
                    font.family: Config.fontFamily
                    font.bold: true
                    font.pixelSize: Config.fontSizeBody
                    color: Config.colText
                }

                Text {
                    Layout.fillWidth: true
                    visible: text.length > 0
                    elide: Text.ElideRight
                    text: root.subtitle
                    font.family: Config.fontFamily
                    font.pixelSize: Config.fontSizeCaption
                    color: Config.colSubtext
                }
            }
        }

        Divider {}

        Flickable {
            id: flick

            Layout.fillWidth: true
            Layout.fillHeight: true
            Layout.preferredHeight: bodyLayout.implicitHeight
            clip: true
            contentWidth: width
            contentHeight: bodyLayout.implicitHeight
            boundsBehavior: Flickable.StopAtBounds

            ScrollIndicator.vertical: ScrollIndicator {}

            ColumnLayout {
                id: bodyLayout

                width: flick.width
                spacing: Config.spacingMedium
            }
        }

        RowLayout {
            id: footerLayout

            Layout.fillWidth: true
            Layout.fillHeight: false
            spacing: Config.spacingSmall
        }
    }
}
