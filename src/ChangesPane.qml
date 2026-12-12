import QtQuick
import QtQuick.Controls
import QtQuick.Controls.Material
import QtQuick.Controls.Basic as Basic
import QtQuick.Layouts
import "Format.js" as Format

// The left side of the Changes tab: every changed file with a tick for
// whether the next commit takes it, and the commit box beneath.
Item {
    id: root
    property alias list: files
    property alias summaryField: summary
    property double now: Date.now()
    // Discarding asks first, in the window.
    signal discardRequested(int index)
    signal discardAllRequested()
    signal dropStashRequested(int index)

    readonly property color muted: Format.muted(theme)
    readonly property color line: Format.border(theme)
    readonly property bool canCommit: summary.text.trim() !== "" && backend.includedCount > 0
                                      && backend.busy === "" && !backend.detached

    function commit() {
        if (canCommit)
            backend.commit(summary.text, description.text)
    }

    Connections {
        target: backend
        function onCommitted() {
            summary.text = ""
            description.text = ""
        }
    }

    ColumnLayout {
        anchors.fill: parent
        spacing: 0

        // Tick or untick everything at once.
        Rectangle {
            Layout.fillWidth: true
            Layout.preferredHeight: 38
            color: Format.panel(theme)
            visible: backend.changes.length > 0

            RowLayout {
                anchors.fill: parent
                anchors.leftMargin: 14
                anchors.rightMargin: 10
                spacing: 10
                TickBox {
                    objectName: "tickAll"
                    tick: backend.includedCount === 0 ? 0
                        : backend.includedCount === backend.changes.length ? 1 : 2
                    onToggled: backend.setAllIncluded(backend.includedCount !== backend.changes.length)
                }
                Label {
                    textFormat: Text.PlainText
                    Layout.fillWidth: true
                    text: qsTr("%Ln changed files", "", backend.changes.length)
                    color: root.muted
                    font.pixelSize: 13
                    font.weight: Font.Medium
                    elide: Text.ElideRight
                }
                Pill {
                    visible: backend.includedCount !== backend.changes.length
                    text: qsTr("%L1 ticked").arg(backend.includedCount)
                    tone: root.muted
                }
                ToolButton {
                    objectName: "changesMenuButton"
                    implicitWidth: 28
                    implicitHeight: 28
                    focusPolicy: Qt.NoFocus
                    text: "⋯"
                    font.pixelSize: 15
                    onClicked: allMenu.popup(this, 0, height)
                    ToolTip.visible: hovered
                    ToolTip.text: qsTr("Stash or discard every change")
                }
            }
            MouseArea {
                anchors.fill: parent
                z: -1
                acceptedButtons: Qt.RightButton
                onClicked: allMenu.popup()
            }
            Rectangle {
                anchors.bottom: parent.bottom
                width: parent.width
                height: 1
                color: root.line
            }
        }

        ListView {
            id: files
            objectName: "changesList"
            Layout.fillWidth: true
            Layout.fillHeight: true
            clip: true
            model: backend.changes
            currentIndex: backend.selectedChange
            boundsBehavior: Flickable.StopAtBounds
            ScrollBar.vertical: ScrollBar {}

            delegate: FileRow {
                required property var modelData
                required property int index
                width: ListView.view.width
                path: modelData.path
                status: modelData.status
                tick: modelData.included ? 1 : 0
                selected: index === backend.selectedChange
                onClicked: backend.selectChange(index)
                onToggled: backend.setIncluded(index, !modelData.included)
                onContextRequested: {
                    backend.selectChange(index)
                    fileMenu.index = index
                    fileMenu.path = modelData.path
                    fileMenu.popup()
                }
            }

            Label {
                textFormat: Text.PlainText
                anchors.centerIn: parent
                width: parent.width - 48
                horizontalAlignment: Text.AlignHCenter
                wrapMode: Text.Wrap
                visible: files.count === 0
                text: qsTr("No local changes")
                color: root.muted
            }
        }

        // Stashed changes wait here, above the commit box, until they are
        // restored or deleted.
        Rectangle {
            id: stashSection
            objectName: "stashSection"
            Layout.fillWidth: true
            Layout.preferredHeight: stashColumn.implicitHeight
            visible: backend.stashes.length > 0
            color: theme.background
            property bool expanded: true

            Rectangle {
                width: parent.width
                height: 1
                color: root.line
            }
            ColumnLayout {
                id: stashColumn
                anchors.left: parent.left
                anchors.right: parent.right
                spacing: 0

                Item {
                    objectName: "stashHeader"
                    Layout.fillWidth: true
                    Layout.preferredHeight: 34
                    RowLayout {
                        anchors.fill: parent
                        anchors.leftMargin: 14
                        anchors.rightMargin: 12
                        spacing: 8
                        Label {
                            textFormat: Text.PlainText
                            text: "\uf187"
                            font.family: "JetBrainsMono Nerd Font"
                            color: root.muted
                        }
                        Label {
                            textFormat: Text.PlainText
                            Layout.fillWidth: true
                            text: qsTr("Stashed changes")
                            font.pixelSize: 14
                            font.bold: true
                            elide: Text.ElideRight
                        }
                        Pill {
                            text: backend.stashes.length
                            tone: root.muted
                        }
                        Label {
                            textFormat: Text.PlainText
                            text: stashSection.expanded ? "▾" : "▸"
                            color: root.muted
                        }
                    }
                    MouseArea {
                        anchors.fill: parent
                        cursorShape: Qt.PointingHandCursor
                        onClicked: {
                            stashSection.expanded = !stashSection.expanded
                            // Folded away, a stash no longer holds the right side.
                            if (!stashSection.expanded)
                                backend.selectStash(-1)
                        }
                    }
                }
                ListView {
                    id: stashList
                    objectName: "stashList"
                    Layout.fillWidth: true
                    Layout.preferredHeight: Math.min(count, 3) * 44
                    visible: stashSection.expanded
                    clip: true
                    model: backend.stashes
                    boundsBehavior: Flickable.StopAtBounds
                    ScrollBar.vertical: ScrollBar {}

                    delegate: Rectangle {
                        id: stashRow
                        required property var modelData
                        required property int index
                        readonly property bool selected: index === backend.selectedStash
                        width: ListView.view.width
                        height: 44
                        color: selected ? Format.selected(theme)
                             : stashArea.containsMouse ? Format.hover(theme)
                             : "transparent"
                        Rectangle {
                            visible: stashRow.selected
                            width: 3
                            height: parent.height
                            color: theme.accent
                        }
                        MouseArea {
                            id: stashArea
                            anchors.fill: parent
                            hoverEnabled: true
                            acceptedButtons: Qt.LeftButton | Qt.RightButton
                            onClicked: mouse => {
                                backend.selectStash(stashRow.index)
                                if (mouse.button === Qt.RightButton) {
                                    stashMenu.index = stashRow.index
                                    stashMenu.popup()
                                }
                            }
                        }
                        ColumnLayout {
                            anchors.fill: parent
                            anchors.leftMargin: 38
                            anchors.rightMargin: 12
                            spacing: 1
                            Item { Layout.fillHeight: true }
                            Label {
                                textFormat: Text.PlainText
                                Layout.fillWidth: true
                                text: stashRow.modelData.message || qsTr("Stashed changes")
                                font.pixelSize: 14
                                font.bold: stashRow.selected
                                elide: Text.ElideRight
                            }
                            Label {
                                textFormat: Text.PlainText
                                Layout.fillWidth: true
                                text: qsTr("%1 · %2").arg(stashRow.modelData.branch)
                                                     .arg(Format.relative(stashRow.modelData.time, root.now, translator.language))
                                font.pixelSize: 12
                                color: root.muted
                                elide: Text.ElideRight
                            }
                            Item { Layout.fillHeight: true }
                        }
                    }
                }
            }
        }

        // The commit box: the message as one box, and the button beneath.
        Rectangle {
            Layout.fillWidth: true
            Layout.preferredHeight: commitBox.implicitHeight + 24
            color: Format.panel(theme)

            Rectangle {
                width: parent.width
                height: 1
                color: root.line
            }

            ColumnLayout {
                id: commitBox
                anchors.fill: parent
                anchors.margins: 12
                spacing: 10

                // Summary and description share one box, as one message.
                Rectangle {
                    id: message
                    objectName: "commitMessage"
                    readonly property bool focused: summary.activeFocus || description.activeFocus
                    Layout.fillWidth: true
                    implicitHeight: messageColumn.implicitHeight + 2
                    radius: Math.min(8, theme.radius)
                    color: Format.inputBg(theme)
                    border.width: 1
                    border.color: focused ? theme.accent : Format.inputBorder(theme)
                    Behavior on border.color { ColorAnimation { duration: 110 } }

                    ColumnLayout {
                        id: messageColumn
                        anchors.left: parent.left
                        anchors.right: parent.right
                        anchors.top: parent.top
                        anchors.margins: 1
                        spacing: 0

                        RowLayout {
                            Layout.fillWidth: true
                            spacing: 0
                            Basic.TextField {
                                id: summary
                                objectName: "summary"
                                Layout.fillWidth: true
                                implicitHeight: 40
                                leftPadding: 11
                                rightPadding: 6
                                placeholderText: qsTr("Summary (required)")
                                font.pixelSize: 14
                                font.weight: summary.length > 0 ? Font.DemiBold : Font.Normal
                                color: Format.fg(theme)
                                placeholderTextColor: Format.subtle(theme)
                                selectionColor: theme.accent
                                selectedTextColor: theme.accentForeground
                                verticalAlignment: TextInput.AlignVCenter
                                background: null
                                onAccepted: root.commit()
                                Keys.onDownPressed: description.forceActiveFocus()
                            }
                            // Git's habit: a summary reads best within 72 characters.
                            Label {
                                textFormat: Text.PlainText
                                objectName: "summaryCount"
                                Layout.rightMargin: 11
                                visible: summary.length >= 50
                                text: 72 - summary.length
                                font.pixelSize: 12
                                font.bold: summary.length > 72
                                color: summary.length > 72 ? (theme.colors.red || "#f7768e") : Format.subtle(theme)
                            }
                        }
                        Rectangle {
                            Layout.fillWidth: true
                            Layout.leftMargin: 11
                            Layout.rightMargin: 11
                            implicitHeight: 1
                            color: message.focused ? Format.tint(theme.accent, 0.25) : Format.borderSubtle(theme)
                        }
                        // Grows with what is written, then scrolls.
                        ScrollView {
                            id: descriptionScroll
                            Layout.fillWidth: true
                            Layout.preferredHeight: Math.min(160, Math.max(66, description.implicitHeight))
                            ScrollBar.horizontal.policy: ScrollBar.AlwaysOff
                            Basic.TextArea {
                                id: description
                                objectName: "description"
                                placeholderText: qsTr("Description")
                                wrapMode: TextEdit.Wrap
                                font.pixelSize: 14
                                leftPadding: 11
                                rightPadding: 11
                                topPadding: 9
                                bottomPadding: 9
                                color: Format.fg(theme)
                                placeholderTextColor: Format.subtle(theme)
                                selectionColor: theme.accent
                                selectedTextColor: theme.accentForeground
                                background: null
                                Keys.onUpPressed: event => {
                                    if (cursorPosition === 0 || positionToRectangle(cursorPosition).y < 1)
                                        summary.forceActiveFocus()
                                    else
                                        event.accepted = false
                                }
                            }
                        }
                    }
                }

                Button {
                    id: commitButton
                    objectName: "commitButton"
                    Layout.fillWidth: true
                    Layout.preferredHeight: 38
                    topInset: 0
                    bottomInset: 0
                    highlighted: true
                    enabled: root.canCommit
                    focusPolicy: Qt.NoFocus
                    hoverEnabled: true
                    Material.roundedScale: theme.radius
                    Material.elevation: 0
                    text: backend.busy === "commit" ? qsTr("Committing…")
                        : backend.detached ? qsTr("Switch to a branch to commit")
                        : backend.includedCount > 0 && backend.includedCount < backend.changes.length
                          ? qsTr("Commit %Ln files to %1", "", backend.includedCount).arg(backend.branch)
                        : qsTr("Commit to %1").arg(backend.branch)
                    onClicked: root.commit()
                    background: Rectangle {
                        radius: Math.min(8, theme.radius)
                        color: !commitButton.enabled ? Format.tint(theme.accent, 0.06)
                             : commitButton.down ? Qt.darker(theme.accent, 1.12)
                             : commitButton.hovered ? Qt.lighter(theme.accent, 1.08)
                             : theme.accent
                        border.width: commitButton.enabled ? 0 : 1
                        border.color: Format.border(theme)
                    }
                    contentItem: Item {
                        id: commitLabel
                        readonly property color color: commitButton.enabled ? theme.accentForeground : Format.subtle(theme)
                        Row {
                            anchors.centerIn: parent
                            spacing: 7
                            Label {
                                textFormat: Text.PlainText
                                anchors.verticalCenter: parent.verticalCenter
                                text: ""
                                font.family: "JetBrainsMono Nerd Font"
                                font.pixelSize: 14
                                color: commitLabel.color
                            }
                            Label {
                                textFormat: Text.PlainText
                                anchors.verticalCenter: parent.verticalCenter
                                width: Math.min(implicitWidth, commitButton.availableWidth - 2 * (keyHint.visible ? keyHint.width + 8 : 0) - 24)
                                text: commitButton.text
                                font.pixelSize: 14
                                font.weight: Font.DemiBold
                                color: commitLabel.color
                                elide: Text.ElideMiddle
                            }
                        }
                        // Ctrl+Enter commits from anywhere on this tab.
                        Label {
                            id: keyHint
                            textFormat: Text.PlainText
                            anchors.right: parent.right
                            anchors.verticalCenter: parent.verticalCenter
                            visible: commitButton.enabled && commitButton.availableWidth > 250
                            text: "Ctrl ↵"
                            font.pixelSize: 12
                            color: Format.tint(theme.accentForeground, 0.7)
                        }
                    }
                }
            }
        }
    }

    // Everything at once.
    Menu {
        id: allMenu
        objectName: "changesMenu"
        Material.roundedScale: Material.MediumScale
        MenuItem {
            text: qsTr("Stash all changes")
            enabled: backend.changes.length > 0 && backend.busy === ""
            onTriggered: backend.stashAll()
        }
        MenuItem {
            text: qsTr("Discard all changes…")
            enabled: backend.changes.length > 0 && backend.busy === ""
            onTriggered: root.discardAllRequested()
        }
    }

    // One file.
    Menu {
        id: fileMenu
        objectName: "fileMenu"
        property int index: -1
        property string path
        Material.roundedScale: Material.MediumScale
        MenuItem {
            text: qsTr("Discard changes…")
            enabled: backend.busy === ""
            onTriggered: root.discardRequested(fileMenu.index)
        }
        MenuItem {
            text: qsTr("Stash changes")
            enabled: backend.busy === ""
            onTriggered: backend.stashChange(fileMenu.index)
        }
        MenuSeparator {}
        MenuItem {
            text: qsTr("Copy path")
            onTriggered: backend.copyText(fileMenu.path)
        }
        MenuItem {
            text: qsTr("Copy full path")
            onTriggered: backend.copyText(backend.currentPath + "/" + fileMenu.path)
        }
    }

    // One stash.
    Menu {
        id: stashMenu
        property int index: -1
        Material.roundedScale: Material.MediumScale
        MenuItem {
            text: qsTr("Restore")
            enabled: backend.busy === ""
            onTriggered: backend.restoreStash(stashMenu.index)
        }
        MenuItem {
            text: qsTr("Delete…")
            enabled: backend.busy === ""
            onTriggered: root.dropStashRequested(stashMenu.index)
        }
    }
}
