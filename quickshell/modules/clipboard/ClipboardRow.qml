import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Io
import Quickshell.Widgets
import qs
import qs.modules.services

// One history entry: text preview or image thumbnail, plus a delete button on hover/selection.
Rectangle {
    id: root

    property var entry
    property bool selected: false
    readonly property bool isImage: root.entry.image.length > 0
    readonly property string previewPath: ClipboardState.previewDir + "/" + root.entry.id

    signal activated
    signal removed

    width: ListView.view ? ListView.view.width : implicitWidth
    implicitHeight: Math.max(Config.launcherRowHeight, content.implicitHeight + Config.spacingSmall * 2)
    radius: Config.radiusSmall
    color: root.selected ? Config.colAccent : hover.hovered ? Config.colSurfaceVariant : "transparent"
    border.width: root.selected ? Config.borderWidth : 0
    border.color: Config.colBorderAccent

    HoverHandler {
        id: hover
    }

    MouseArea {
        anchors.fill: parent
        cursorShape: Qt.PointingHandCursor
        onClicked: root.activated()
    }

    // Only runs for rows the ListView actually creates, so a long history of screenshots
    // isn't decoded up front.
    Process {
        running: root.isImage
        command: ["sh", "-c", "umask 077; mkdir -p \"$1\" && cliphist decode \"$2\" > \"$1/$2\"", "sh", ClipboardState.previewDir, root.entry.id]
        onExited: exitCode => {
            if (exitCode === 0)
                thumbnail.source = "file://" + root.previewPath;
        }
    }

    RowLayout {
        id: content

        anchors.fill: parent
        anchors.leftMargin: Config.spacingLarge
        anchors.rightMargin: Config.spacingLarge
        spacing: Config.spacingLarge

        Image {
            id: thumbnail

            visible: root.isImage
            Layout.preferredWidth: Config.tileHeight * 2
            Layout.preferredHeight: Config.tileHeight
            sourceSize.height: Config.tileHeight * 2
            fillMode: Image.PreserveAspectFit
            horizontalAlignment: Image.AlignLeft
            asynchronous: true
            cache: false
        }

        Text {
            Layout.fillWidth: true
            text: root.entry.text
            textFormat: Text.PlainText
            wrapMode: Text.Wrap
            maximumLineCount: 2
            elide: Text.ElideRight
            font.family: Config.fontFamily
            font.pixelSize: root.isImage ? Config.fontSizeCaption : Config.fontSizeBody
            color: root.selected ? Config.colAccentText : root.isImage ? Config.colSubtext : Config.colText
        }

        IconImage {
            opacity: root.selected || hover.hovered ? 1 : 0
            source: Quickshell.iconPath("window-close-symbolic", "window-close")
            implicitSize: Config.iconSizeSmall

            MouseArea {
                anchors.fill: parent
                anchors.margins: -Config.spacingSmall
                cursorShape: Qt.PointingHandCursor
                onClicked: root.removed()
            }
        }
    }
}
