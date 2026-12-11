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
    Material.roundedScale: theme.radius
    background: PopupFrame {}
    readonly property color muted: Format.muted(theme)
    readonly property bool rightToLeft: Qt.application.layoutDirection === Qt.RightToLeft

    onOpened: source.reset()

    // A finished clone is open in the window, so Settings steps aside.
    Connections {
        target: backend
        enabled: root.opened
        function onCloned() { root.close() }
    }

    ColumnLayout {
        width: root.availableWidth
        spacing: 10
        LayoutMirroring.enabled: root.rightToLeft
        LayoutMirroring.childrenInherit: true

        Label {
            textFormat: Text.PlainText
            text: qsTr("Appearance").toUpperCase()
            font.pixelSize: 10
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
            font.pixelSize: 10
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
            radius: Math.min(6, theme.radius)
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
                        Label {
                            textFormat: Text.PlainText
                            text: ""
                            font.family: "JetBrainsMono Nerd Font"
                            font.pixelSize: 14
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
                            objectName: "removeFolder"
                            text: ""
                            font.family: "JetBrainsMono Nerd Font"
                            font.pixelSize: 13
                            focusPolicy: Qt.NoFocus
                            implicitWidth: 32
                            implicitHeight: 32
                            Material.roundedScale: theme.radius
                            Material.foreground: hovered ? (theme.colors.red || theme.accent) : root.muted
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
