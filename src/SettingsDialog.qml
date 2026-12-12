import QtQuick
import QtQuick.Controls
import QtQuick.Controls.Material
import QtQuick.Layouts
import "Format.js" as Format

// Settings: light, dark or the system's look, and the folders searched for
// repositories, with a way to add one or clone a repository into one.
Dialog {
    id: root
    modal: true
    focus: true
    padding: 20
    topPadding: 8
    title: qsTr("Settings")
    header: Label {
        textFormat: Text.PlainText
        text: root.title
        padding: root.padding
        bottomPadding: 6
        font.pixelSize: 21
        font.weight: Font.DemiBold
        color: Format.fg(theme)
    }
    Material.roundedScale: theme.radius
    background: PopupFrame { backdrop: root.parent }
    Overlay.modal: Rectangle { color: Format.scrim(theme) }
    height: Math.min(implicitHeight, parent.height - 24)
    readonly property color muted: Format.muted(theme)
    readonly property bool rightToLeft: Qt.application.layoutDirection === Qt.RightToLeft

    onOpened: {
        source.reset()
        scroll.contentY = 0
    }

    // A finished clone is open in the window, so Settings steps aside.
    Connections {
        target: backend
        enabled: root.opened
        function onCloned() { root.close() }
    }

    contentItem: FolderScroll {
        id: scroll
        form: source

        ColumnLayout {
            width: scroll.width
            spacing: 10
            LayoutMirroring.enabled: root.rightToLeft
            LayoutMirroring.childrenInherit: true

            Label {
                textFormat: Text.PlainText
                text: qsTr("Appearance").toUpperCase()
                font.pixelSize: 11
                font.bold: true
                font.letterSpacing: 0.6
                color: root.muted
            }

            AppearanceSwitch {
                Layout.fillWidth: true
            }
            Label {
                textFormat: Text.PlainText
                Layout.fillWidth: true
                text: !theme.omarchy ? (theme.mode === "system" ? qsTr("Follows your system's light or dark setting.")
                                                                : qsTr("Uses Cleartree's own colors."))
                    : theme.mode === "system" ? qsTr("Follows your Omarchy theme.")
                                              : qsTr("Uses your Omarchy theme when it matches, and Cleartree's own colors otherwise.")
                wrapMode: Text.Wrap
                font.pixelSize: 12
                color: root.muted
            }

            Item { implicitHeight: 6 }

            Label {
                textFormat: Text.PlainText
                text: qsTr("Repository folders").toUpperCase()
                font.pixelSize: 11
                font.bold: true
                font.letterSpacing: 0.6
                color: root.muted
            }
            Label {
                textFormat: Text.PlainText
                Layout.fillWidth: true
                text: qsTr("Cleartree looks for repositories inside these folders.")
                wrapMode: Text.Wrap
                font.pixelSize: 12
                color: root.muted
            }

            Rectangle {
                Layout.fillWidth: true
                implicitHeight: Math.max(44, Math.min(folders.contentHeight, 220)) + 2
                radius: 6
                color: "transparent"
                border.width: 1
                border.color: Format.border(theme)
                clip: true

                ListView {
                    id: folders
                    objectName: "folderList"
                    anchors.fill: parent
                    anchors.margins: 1
                    model: backend.roots
                    boundsBehavior: Flickable.StopAtBounds
                    ScrollBar.vertical: ScrollBar {}

                    delegate: Rectangle {
                        id: folderRow
                        required property string modelData
                        required property int index
                        width: ListView.view.width
                        height: 40
                        color: rowHover.hovered ? Format.hover(theme) : "transparent"
                        HoverHandler { id: rowHover }

                        Rectangle {
                            visible: folderRow.index > 0
                            width: parent.width
                            height: 1
                            color: Format.borderSubtle(theme)
                        }
                        RowLayout {
                            anchors.fill: parent
                            anchors.leftMargin: 12
                            anchors.rightMargin: 6
                            spacing: 10
                            UiIcon {
                                name: "folder"
                                size: 17
                                color: root.muted
                            }
                            Label {
                                textFormat: Text.PlainText
                                Layout.fillWidth: true
                                text: folderRow.modelData
                                font.pixelSize: 13
                                color: Format.fg(theme)
                                elide: Text.ElideLeft
                            }
                            ToolButton {
                                id: removeFolder
                                objectName: "removeFolder"
                                contentItem: UiIcon {
                                    name: "close"
                                    size: 16
                                    color: removeFolder.hovered ? (theme.colors.red || theme.accent) : root.muted
                                }
                                focusPolicy: Qt.NoFocus
                                implicitWidth: 32
                                implicitHeight: 32
                                Material.roundedScale: theme.radius
                                ToolTip.visible: hovered
                                ToolTip.text: qsTr("Remove folder")
                                onClicked: backend.removeRoot(folderRow.modelData)
                            }
                        }
                    }

                    Label {
                        textFormat: Text.PlainText
                        anchors.centerIn: parent
                        visible: folders.count === 0
                        text: qsTr("No folders yet. Add one below.")
                        font.pixelSize: 12
                        color: root.muted
                    }
                }
            }

            FolderSource {
                id: source
                Layout.fillWidth: true
                Layout.topMargin: 4
            }
        }
    }

    footer: DialogButtonBox {
        LayoutMirroring.enabled: root.rightToLeft
        LayoutMirroring.childrenInherit: true
        background: null
        Button {
            text: qsTr("Done")
            flat: true
            DialogButtonBox.buttonRole: DialogButtonBox.AcceptRole
            Material.roundedScale: theme.radius
        }
    }
}
