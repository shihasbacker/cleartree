import QtQuick
import QtQuick.Controls
import QtQuick.Controls.Material
import QtQuick.Layouts
import "Format.js" as Format

// Clones a repository from a URL into a new folder inside a location: one of
// the folders Cleartree searches, picked with one click, or any other folder,
// typed or chosen with Browse, made if it isn't there. Says where the clone
// will go before it starts, shows git's progress while it runs, and opens the
// repository when it is done.
ColumnLayout {
    id: root
    spacing: 8
    readonly property color muted: Format.muted(theme)
    // The folder name follows the URL until the user types one of their own.
    property bool nameEdited: false
    // backend.roots is read so the plan is worked out again when it changes.
    readonly property var plan: (backend.roots, backend.clonePlan(url.text, location.text, name.text))
    readonly property bool ready: plan.problem === "" && !backend.cloning

    function reset() {
        url.text = ""
        name.text = ""
        nameEdited = false
        location.text = backend.defaultCloneLocation()
        error.text = ""
    }
    function focusUrl() { url.forceActiveFocus() }
    function start() {
        if (!ready)
            return
        error.text = ""
        backend.cloneRepository(url.text, location.text, name.text)
    }

    Component.onCompleted: reset()

    // Only the adder on screen answers the chooser and the clone.
    Connections {
        target: backend
        enabled: root.visible
        function onFolderPickFailed(message) { error.text = message }
        function onCloneLocationPicked(path) { location.text = path }
        function onCloneFailed(message) { error.text = message }
        function onCloned(path) { root.reset() }
    }

    InputField {
        id: url
        objectName: "cloneUrl"
        Layout.fillWidth: true
        glyph: ""
        enabled: !backend.cloning
        placeholderText: qsTr("Repository URL, like https://github.com/owner/repo.git")
        onTextChanged: {
            error.text = ""
            if (!root.nameEdited)
                name.text = backend.repositoryName(text)
        }
        onAccepted: root.start()
    }

    RowLayout {
        Layout.fillWidth: true
        spacing: 6
        InputField {
            id: location
            objectName: "cloneLocation"
            Layout.fillWidth: true
            glyph: ""
            enabled: !backend.cloning
            placeholderText: qsTr("Where to put it, like ~/Code")
            onTextChanged: error.text = ""
            onAccepted: root.start()
            ToolTip.visible: hovered && text !== ""
            ToolTip.text: text
            ToolTip.delay: 600
        }
        Label {
            textFormat: Text.PlainText
            text: "/"
            font.pixelSize: 14
            color: root.muted
        }
        InputField {
            id: name
            objectName: "cloneName"
            Layout.preferredWidth: 140
            enabled: !backend.cloning
            placeholderText: qsTr("Folder name")
            onTextEdited: {
                error.text = ""
                root.nameEdited = text !== ""
            }
            onAccepted: root.start()
        }
        Button {
            objectName: "browseCloneLocation"
            text: qsTr("Browse…")
            flat: true
            enabled: !backend.cloning
            focusPolicy: Qt.NoFocus
            Material.roundedScale: theme.radius
            ToolTip.visible: hovered
            ToolTip.text: qsTr("Choose a folder, or make a new one")
            ToolTip.delay: 600
            onClicked: {
                error.text = ""
                backend.browseCloneLocation()
            }
        }
    }

    // The folders Cleartree already searches, one click away.
    Flow {
        Layout.fillWidth: true
        visible: backend.roots.length > 0
        spacing: 6
        Label {
            textFormat: Text.PlainText
            height: 24
            verticalAlignment: Text.AlignVCenter
            rightPadding: 2
            text: qsTr("Put it in")
            font.pixelSize: 12
            color: root.muted
        }
        Repeater {
            model: backend.roots
            delegate: Rectangle {
                id: chip
                required property string modelData
                readonly property bool chosen: root.plan.location === modelData
                objectName: "cloneInto-" + chipLabel.text
                width: chipRow.implicitWidth + 18
                height: 24
                radius: 12
                color: chosen ? Format.tint(theme.accent, theme.light ? 0.14 : 0.18)
                     : chipArea.containsMouse ? Format.hover(theme) : "transparent"
                border.width: 1
                border.color: chosen ? Format.tint(theme.accent, 0.45) : Format.inputBorder(theme)
                opacity: backend.cloning ? 0.5 : 1

                Row {
                    id: chipRow
                    anchors.centerIn: parent
                    spacing: 5
                    Label {
                        textFormat: Text.PlainText
                        anchors.verticalCenter: parent.verticalCenter
                        text: ""
                        font.family: "JetBrainsMono Nerd Font"
                        font.pixelSize: 11
                        color: chip.chosen ? theme.accent : root.muted
                    }
                    Label {
                        id: chipLabel
                        textFormat: Text.PlainText
                        anchors.verticalCenter: parent.verticalCenter
                        text: chip.modelData.split("/").pop() || chip.modelData
                        font.pixelSize: 12
                        font.bold: chip.chosen
                        color: chip.chosen ? Format.fg(theme) : root.muted
                    }
                }
                MouseArea {
                    id: chipArea
                    anchors.fill: parent
                    hoverEnabled: true
                    enabled: !backend.cloning
                    cursorShape: Qt.PointingHandCursor
                    onClicked: location.text = chip.modelData
                }
                ToolTip.visible: chipArea.containsMouse
                ToolTip.text: chip.modelData
                ToolTip.delay: 400
            }
        }
    }

    // What will happen, or why it can't yet.
    ColumnLayout {
        Layout.fillWidth: true
        spacing: 2
        visible: !backend.cloning && error.text === "" && url.text.trim() !== ""
        Label {
            textFormat: Text.PlainText
            objectName: "clonePlan"
            Layout.fillWidth: true
            text: root.plan.problem !== "" ? root.plan.problem : qsTr("Clones into %1").arg(root.plan.target)
            wrapMode: Text.WrapAnywhere
            font.pixelSize: 12
            color: root.plan.problem !== "" ? root.muted : Format.fg(theme)
        }
        Label {
            textFormat: Text.PlainText
            Layout.fillWidth: true
            visible: root.plan.problem === "" && root.plan.addsFolder
            text: qsTr("Cleartree will look for repositories in %1 from now on.").arg(root.plan.location)
            wrapMode: Text.WrapAnywhere
            font.pixelSize: 12
            color: root.muted
        }
    }

    // git's own progress while it runs.
    RowLayout {
        Layout.fillWidth: true
        visible: backend.cloning
        spacing: 10
        BusyIndicator {
            implicitWidth: 22
            implicitHeight: 22
            padding: 0
            running: backend.cloning
            Material.accent: theme.accent
        }
        Label {
            textFormat: Text.PlainText
            objectName: "cloneProgress"
            Layout.fillWidth: true
            text: backend.cloneProgress !== "" ? backend.cloneProgress : qsTr("Cloning…")
            elide: Text.ElideRight
            font.pixelSize: 12
            color: root.muted
        }
    }

    Label {
        id: error
        textFormat: Text.PlainText
        objectName: "cloneError"
        Layout.fillWidth: true
        visible: text !== ""
        wrapMode: Text.Wrap
        font.pixelSize: 12
        color: theme.colors.red || theme.accent
    }

    RowLayout {
        Layout.fillWidth: true
        Layout.topMargin: 2
        spacing: 8
        Item { Layout.fillWidth: true }
        Button {
            objectName: "cancelClone"
            visible: backend.cloning
            text: qsTr("Cancel")
            flat: true
            focusPolicy: Qt.NoFocus
            Material.roundedScale: theme.radius
            onClicked: backend.cancelClone()
        }
        Button {
            id: cloneButton
            objectName: "cloneButton"
            text: backend.cloning ? qsTr("Cloning…") : qsTr("Clone")
            enabled: root.ready
            highlighted: true
            focusPolicy: Qt.NoFocus
            Material.roundedScale: theme.radius
            Material.elevation: 0
            Material.accent: theme.accent
            onClicked: root.start()
            // A highlighted Material button ignores Material.foreground, so
            // its caption is drawn here to read on any accent.
            contentItem: Label {
                textFormat: Text.PlainText
                text: cloneButton.text
                font.pixelSize: 13
                font.bold: true
                color: theme.accentForeground
                opacity: cloneButton.enabled ? 1 : 0.6
                horizontalAlignment: Text.AlignHCenter
                verticalAlignment: Text.AlignVCenter
            }
        }
    }
}
