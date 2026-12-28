import QtQuick // for Text
import QtQuick.Layouts
import Quickshell // for PanelWindow
import Quickshell.Wayland
import Quickshell.Widgets
import qs
import qs.modules.components
import qs.modules.controlcenter
import qs.modules.infopanel
import qs.modules.services

Variants {
    model: Quickshell.screens

    delegate: WlrLayershell {
        id: bar

        required property ShellScreen modelData

        // Fullscreen windows cover the Top layer, and with it any popup hanging off the bar.
        // Mod+N can open the info panel from there, so lift the bar while it's showing.
        layer: raised.active ? WlrLayer.Overlay : WlrLayer.Top
        screen: modelData
        implicitHeight: Config.barHeight
        color: 'transparent'

        anchors {
            top: true
            left: true
            right: true
        }

        margins {
            top: 0
            left: 0
            right: 0
        }

        // A popup only gets the keyboard (and closes on Escape or an outside click) when it was
        // opened by a click. For the keybind, this invisible surface does that job instead: it
        // takes the keyboard and every click except those on the bar and the panel itself.
        Loader {
            active: infoPanel.popupOpen && infoPanel.openedByKey

            sourceComponent: WlrLayershell {
                id: catcher

                screen: bar.modelData
                layer: WlrLayer.Overlay
                namespace: "infopanel-catcher"
                color: "transparent"
                exclusionMode: ExclusionMode.Ignore
                keyboardFocus: WlrKeyboardFocus.Exclusive

                anchors {
                    top: true
                    bottom: true
                    left: true
                    right: true
                }

                mask: Region {
                    width: catcher.width
                    height: catcher.height

                    Region {
                        width: catcher.width
                        height: Config.barHeight
                        intersection: Intersection.Subtract
                    }

                    Region {
                        x: Math.round((catcher.width - Config.infoPanelWidth) / 2)
                        y: Config.barHeight + Config.popupGap
                        width: Config.infoPanelWidth
                        height: infoPanel.popupHeight
                        intersection: Intersection.Subtract
                    }
                }

                Component.onCompleted: Qt.callLater(() => keys.forceActiveFocus())

                Item {
                    id: keys

                    anchors.fill: parent
                    focus: true
                    Keys.onEscapePressed: infoPanel.close()
                }

                MouseArea {
                    anchors.fill: parent
                    onClicked: infoPanel.close()
                }
            }
        }

        Rectangle {
            id: barContainer

            anchors.fill: parent
            color: Qt.rgba(Config.colSurface.r, Config.colSurface.g, Config.colSurface.b, Config.surfaceOpacity)
            radius: Config.appletRadHeight / 2
            border.width: Config.borderWidth
            border.color: Config.colDivider

            CloseDelay {
                id: raised

                open: infoPanel.popupOpen
            }

            InfoPanel {
                id: infoPanel

                anchors.centerIn: parent
            }

            RowLayout {
                id: leftLayout

                spacing: Config.appletSpacing
                anchors.verticalCenter: parent.verticalCenter
                anchors.left: parent.left
                anchors.leftMargin: 2

                Rectangle {
                    id: widgetToggle

                    implicitWidth: Config.pillHeight
                    implicitHeight: Config.pillHeight
                    radius: Config.radiusPill
                    color: DesktopWidgetsState.open ? Config.colAccent : Config.colSurfaceVariant
                    border.width: Config.borderWidth
                    border.color: DesktopWidgetsState.open ? Config.colBorderAccent : Config.colBorder

                    IconImage {
                        anchors.centerIn: parent
                        source: Quickshell.iconPath("view-grid-symbolic", "view-grid")
                        implicitSize: Config.iconSizeMedium
                    }

                    MouseArea {
                        anchors.fill: parent
                        cursorShape: Qt.PointingHandCursor
                        onClicked: DesktopWidgetsState.toggle()
                    }

                }

                Rectangle {
                    id: titlePill

                    Layout.preferredHeight: Config.pillHeight
                    implicitWidth: titleText.width + Config.pillPaddingHorizontal
                    radius: Config.radiusPill
                    color: Config.colSurfaceVariant
                    border.width: Config.borderWidth
                    border.color: Config.colBorder
                    visible: ActiveWindow.title.length > 0

                    Text {
                        id: titleText

                        anchors.centerIn: parent
                        width: Math.min(implicitWidth, Config.panelWindowTitleMaxWidth - Config.pillPaddingHorizontal)
                        elide: Text.ElideRight
                        text: ActiveWindow.title
                        font.family: Config.fontFamily
                        font.bold: true
                        font.pixelSize: Config.fontSizeCaption
                        color: Config.colText
                    }

                }

            }

            RowLayout {
                id: rightLayout

                spacing: Config.appletSpacing
                anchors.verticalCenter: parent.verticalCenter
                anchors.right: parent.right
                anchors.rightMargin: 2

                RecordingIndicator {
                }

                SystemTray {
                }

                ControlCenter {
                    Layout.rightMargin: Config.appletSpacing / 2
                }

            }

        }

    }

}
