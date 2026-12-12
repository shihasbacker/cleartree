import QtQuick
import QtQuick.Controls
import QtQuick.Controls.Material
import QtQuick.Layouts
import "Format.js" as Format

// Adds a folder to search for repositories: typed as a path, or picked with
// Browse in the desktop's own folder chooser. Says why when a folder can't
// be added.
ColumnLayout {
    id: root
    spacing: 6
    // Browse is the button to press first in the welcome dialog.
    property bool browseFirst: false

    function add(path) {
        if (backend.addRoot(path)) {
            field.text = ""
            error.text = ""
        } else {
            error.text = backend.roots.indexOf(path) >= 0 ? qsTr("That folder is already in the list")
                                                          : qsTr("No such folder")
        }
    }
    function reset() {
        field.text = ""
        error.text = ""
    }

    // Only the adder on screen answers the chooser.
    Connections {
        target: backend
        enabled: root.visible
        function onFolderPickFailed(message) { error.text = message }
    }

    RowLayout {
        Layout.fillWidth: true
        spacing: 8
        InputField {
            id: field
            objectName: "folderPath"
            Layout.fillWidth: true
            iconName: "folder"
            placeholderText: qsTr("Folder path, like ~/Code")
            onTextChanged: error.text = ""
            onAccepted: if (text.trim() !== "") root.add(text)
        }
        Button {
            objectName: "addFolder"
            text: qsTr("Add")
            flat: true
            enabled: field.text.trim() !== ""
            focusPolicy: Qt.NoFocus
            Material.roundedScale: theme.radius
            onClicked: root.add(field.text)
        }
        Button {
            id: browse
            objectName: "browseFolder"
            text: qsTr("Browse…")
            flat: !root.browseFirst
            highlighted: root.browseFirst
            focusPolicy: Qt.NoFocus
            Material.roundedScale: theme.radius
            Material.elevation: 0
            onClicked: {
                error.text = ""
                backend.browseFolder()
            }
            // A highlighted Material button ignores Material.foreground, so
            // its caption is drawn here to read on any accent.
            contentItem: Label {
                textFormat: Text.PlainText
                text: browse.text
                font.pixelSize: 13
                font.bold: root.browseFirst
                color: root.browseFirst ? theme.accentForeground : Format.fg(theme)
                horizontalAlignment: Text.AlignHCenter
                verticalAlignment: Text.AlignVCenter
            }
        }
    }
    Label {
        id: error
        textFormat: Text.PlainText
        Layout.fillWidth: true
        visible: text !== ""
        font.pixelSize: 12
        color: theme.colors.red || theme.accent
    }
}
