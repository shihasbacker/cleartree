import QtQuick
import QtQuick.Controls
import QtQuick.Controls.Material
import QtQuick.Dialogs
import QtQuick.Layouts
import "Format.js" as Format

// Settings: light, dark or the system's look, and the folders searched for
// repositories.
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

    function addFolder(path) {
        if (backend.addRoot(path)) {
            folderPath.text = ""
            folderError.text = ""
        } else {
            folderError.text = backend.roots.indexOf(path) >= 0 ? qsTr("That folder is already in the list")
                                                                : qsTr("No such folder")
        }
    }

    onOpened: {
        folderPath.text = ""
        folderError.text = ""
    }

    FolderDialog {
        id: picker
        title: qsTr("Add a folder")
        onAccepted: root.addFolder(selectedFolder.toString())
    }

    ColumnLayout {
        width: root.availableWidth
        spacing: 10
        LayoutMirroring.enabled: root.rightToLeft
        LayoutMirroring.childrenInherit: true

        Label {
            text: qsTr("Appearance").toUpperCase()
            font.pixelSize: 10
            font.bold: true
            font.letterSpacing: 0.6
            color: root.muted
        }

        // A segmented switch: System, Light, Dark.
        Rectangle {
            Layout.fillWidth: true
            implicitHeight: 36
            radius: Math.min(8, theme.radius)
            color: Format.inputBg(theme)
            border.width: 1
            border.color: Format.inputBorder(theme)

            RowLayout {
                anchors.fill: parent
                anchors.margins: 3
                spacing: 3
                Repeater {
                    model: [
                        { mode: "system", glyph: "", label: qsTr("System") },
                        { mode: "light", glyph: "", label: qsTr("Light") },
                        { mode: "dark", glyph: "", label: qsTr("Dark") }
                    ]
                    delegate: Rectangle {
                        id: segment
                        required property var modelData
                        objectName: "appearance-" + modelData.mode
                        readonly property bool chosen: theme.mode === modelData.mode
                        Layout.fillWidth: true
                        Layout.fillHeight: true
                        radius: Math.max(0, Math.min(6, theme.radius - 2))
                        color: chosen ? theme.background
                             : segmentArea.containsMouse ? Format.hover(theme) : "transparent"
                        border.width: chosen ? 1 : 0
                        border.color: Format.inputBorder(theme)

                        Row {
                            anchors.centerIn: parent
                            spacing: 7
                            Label {
                                anchors.verticalCenter: parent.verticalCenter
                                text: segment.modelData.glyph
                                font.family: "JetBrainsMono Nerd Font"
                                font.pixelSize: 13
                                color: segment.chosen ? theme.accent : root.muted
                            }
                            Label {
                                anchors.verticalCenter: parent.verticalCenter
                                text: segment.modelData.label
                                font.pixelSize: 13
                                font.bold: segment.chosen
                                color: segment.chosen ? Format.fg(theme) : root.muted
                            }
                        }
                        MouseArea {
                            id: segmentArea
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: theme.mode = segment.modelData.mode
                        }
                    }
                }
            }
        }
        Label {
            Layout.fillWidth: true
            text: theme.mode === "system" ? qsTr("Follows your Omarchy theme.")
                                          : qsTr("Uses your Omarchy theme when it matches, and Branchyard's own colors otherwise.")
            wrapMode: Text.Wrap
            font.pixelSize: 12
            color: root.muted
        }

        Item { implicitHeight: 6 }

        Label {
            text: qsTr("Repository folders").toUpperCase()
            font.pixelSize: 10
            font.bold: true
            font.letterSpacing: 0.6
            color: root.muted
        }
        Label {
            Layout.fillWidth: true
            text: qsTr("Branchyard looks for repositories inside these folders.")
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
                            text: ""
                            font.family: "JetBrainsMono Nerd Font"
                            font.pixelSize: 14
                            color: root.muted
                        }
                        Label {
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
                    anchors.centerIn: parent
                    visible: folders.count === 0
                    text: qsTr("No folders yet. Add one below.")
                    font.pixelSize: 12
                    color: root.muted
                }
            }
        }

        RowLayout {
            Layout.fillWidth: true
            spacing: 8
            InputField {
                id: folderPath
                objectName: "folderPath"
                Layout.fillWidth: true
                glyph: ""
                placeholderText: qsTr("Folder path, like ~/Code")
                onTextChanged: folderError.text = ""
                onAccepted: if (text.trim() !== "") root.addFolder(text)
            }
            Button {
                objectName: "addFolder"
                text: qsTr("Add")
                flat: true
                enabled: folderPath.text.trim() !== ""
                focusPolicy: Qt.NoFocus
                Material.roundedScale: theme.radius
                onClicked: root.addFolder(folderPath.text)
            }
            Button {
                text: qsTr("Browse…")
                flat: true
                focusPolicy: Qt.NoFocus
                Material.roundedScale: theme.radius
                onClicked: picker.open()
            }
        }
        Label {
            id: folderError
            Layout.fillWidth: true
            visible: text !== ""
            font.pixelSize: 12
            color: theme.colors.red || theme.accent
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
