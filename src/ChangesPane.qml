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
    signal historyRequested(int index)
    // Discarding asks first, in the window.
    signal discardRequested(int index)
    signal discardAllRequested()
    signal dropStashRequested(int index)

    readonly property color muted: Format.muted(theme)
    readonly property color line: Format.border(theme)
    readonly property bool canCommit: summary.text.trim() !== "" && backend.includedCount > 0
                                      && backend.busy === "" && !backend.detached && backend.conflicts.length === 0

    function commit() {
        if (canCommit)
            backend.commit(summary.text, description.text)
    }

    property bool loadingDraft: true
    function loadDraft() {
        loadingDraft = true
        const draft = backend.draft()
        summary.text = draft.summary || ""
        description.text = draft.description || ""
        summary.cursorPosition = 0
        description.cursorPosition = 0
        loadingDraft = false
    }
    function saveDraft() {
        if (!loadingDraft)
            backend.updateDraft(summary.text, description.text)
    }
    Component.onCompleted: loadDraft()
    Connections {
        target: backend
        function onDraftLoaded() { root.loadDraft() }
    }

    ColumnLayout {
        anchors.fill: parent
        spacing: 0

        // Tick or untick everything at once.
        Rectangle {
            Layout.fillWidth: true
            Layout.preferredHeight: 40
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
                    font.weight: Font.DemiBold
                    elide: Text.ElideRight
                }
                Pill {
                    visible: backend.includedCount !== backend.changes.length
                    text: qsTr("%L1 ticked").arg(backend.includedCount)
                    tone: root.muted
                }
                IconButton {
                    objectName: "changesMenuButton"
                    iconName: "more"
                    text: qsTr("Stash or discard every change")
                    onClicked: allMenu.popup(this, 0, height)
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
            Layout.topMargin: 4
            Layout.fillWidth: true
            Layout.fillHeight: true
            clip: true
            visible: !recent.visible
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
                // A deleted file has no working copy to open.
                onDoubleClicked: if (modelData.status !== "D") backend.openChangedFile(modelData.path)
                onToggled: backend.setIncluded(index, !modelData.included)
                onContextRequested: {
                    backend.selectChange(index)
                    fileMenu.index = index
                    fileMenu.path = modelData.path
                    fileMenu.status = modelData.status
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

        // Reuse the loaded history only when it represents the whole branch.
        ColumnLayout {
            id: recent
            visible: backend.changes.length === 0 && backend.commits.length > 0
                     && backend.historyQuery === "" && !backend.commitsFiltered
            Layout.fillWidth: true
            Layout.fillHeight: true
            spacing: 2
            Label {
                textFormat: Text.PlainText
                Layout.leftMargin: 16
                Layout.topMargin: 14
                Layout.bottomMargin: 4
                text: qsTr("Recent commits")
                color: root.muted
                font.pixelSize: 13
                font.weight: Font.DemiBold
            }
            ListView {
                objectName: "recentCommits"
                Layout.fillWidth: true
                Layout.fillHeight: true
                clip: true
                boundsBehavior: Flickable.StopAtBounds
                ScrollBar.vertical: ScrollBar {}
                model: recent.visible ? backend.commits.slice(0, 3) : []
                delegate: CommitRow {
                    now: root.now
                    onClicked: root.historyRequested(index)
                }
            }
        }

        // Stashed changes wait here, above the commit box, until they are
        // restored or deleted.
        Rectangle {
            id: stashSection
            objectName: "stashSection"
            Layout.fillWidth: true
            Layout.leftMargin: 12
            Layout.rightMargin: 12
            Layout.topMargin: 8
            Layout.preferredHeight: stashColumn.implicitHeight + 10
            visible: backend.stashes.length > 0
            radius: 12
            color: message.color
            border.color: root.line
            property bool expanded: true

            ColumnLayout {
                id: stashColumn
                anchors.fill: parent
                anchors.margins: 5
                spacing: 2

                Basic.AbstractButton {
                    id: stashHeader
                    objectName: "stashHeader"
                    Layout.fillWidth: true
                    implicitHeight: 32
                    horizontalPadding: 9
                    hoverEnabled: true
                    text: qsTr("Stashes")
                    Accessible.expandable: true
                    Accessible.expanded: stashSection.expanded
                    onClicked: {
                        stashSection.expanded = !stashSection.expanded
                        if (!stashSection.expanded)
                            backend.selectStash(-1)
                    }
                    background: Rectangle {
                        radius: 8
                        color: stashHeader.hovered ? Format.hover(theme) : "transparent"
                    }
                    contentItem: RowLayout {
                        spacing: 8
                        UiIcon {
                            name: "archive"
                            size: 17
                            color: theme.accent
                        }
                        Label {
                            textFormat: Text.PlainText
                            text: stashHeader.text
                            font.pixelSize: Format.bodySize
                            font.weight: Font.DemiBold
                            color: Format.fg(theme)
                        }
                        Pill {
                            text: backend.stashes.length
                            tone: root.muted
                        }
                        Item { Layout.fillWidth: true }
                        UiIcon {
                            name: "chevron"
                            size: 16
                            rotation: stashSection.expanded ? 0 : -90
                            color: stashHeader.hovered ? theme.accent : root.muted
                            Behavior on rotation { NumberAnimation { duration: 120 } }
                        }
                    }
                }
                ListView {
                    id: stashList
                    objectName: "stashList"
                    readonly property int rowHeight: 48
                    // Leave space for the file list when the window is short or the message grows.
                    readonly property int rows: Math.max(1, Math.floor((root.height - message.implicitHeight - 160) / rowHeight))
                    Layout.fillWidth: true
                    Layout.preferredHeight: Math.min(count, rows, 3) * rowHeight
                    visible: stashSection.expanded
                    clip: true
                    model: backend.stashes
                    boundsBehavior: Flickable.StopAtBounds
                    ScrollBar.vertical: ScrollBar {}

                    delegate: Item {
                        id: stashRow
                        required property var modelData
                        required property int index
                        readonly property bool selected: index === backend.selectedStash
                        width: ListView.view.width
                        height: stashList.rowHeight
                        Rectangle {
                            anchors.fill: parent
                            anchors.topMargin: 1
                            anchors.bottomMargin: 1
                            radius: 8
                            color: stashRow.selected ? Format.selected(theme)
                                 : stashArea.containsMouse ? Format.hover(theme) : "transparent"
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
                            anchors.verticalCenter: parent.verticalCenter
                            anchors.left: parent.left
                            anchors.right: parent.right
                            anchors.leftMargin: 10
                            anchors.rightMargin: 12
                            spacing: 2
                            Label {
                                textFormat: Text.PlainText
                                Layout.fillWidth: true
                                text: stashRow.modelData.message || qsTr("Stashed changes")
                                color: Format.fg(theme)
                                font.pixelSize: Format.bodySize
                                font.weight: stashRow.selected ? Font.DemiBold : Font.Medium
                                elide: Text.ElideRight
                            }
                            RowLayout {
                                Layout.fillWidth: true
                                spacing: 5
                                UiIcon {
                                    name: "branch"
                                    size: 13
                                    color: stashRow.selected ? theme.accent : root.muted
                                }
                                Label {
                                    Layout.fillWidth: true
                                    textFormat: Text.PlainText
                                    text: stashRow.modelData.branch
                                    font.pixelSize: 12
                                    color: root.muted
                                    elide: Text.ElideMiddle
                                }
                                Label {
                                    textFormat: Text.PlainText
                                    text: Format.relative(stashRow.modelData.time, root.now, translator.language)
                                    font.pixelSize: 12
                                    color: root.muted
                                }
                            }
                        }
                    }
                }
            }
        }

        // The message and its destination stay together as the sidebar resizes.
        Rectangle {
            id: message
            objectName: "commitMessage"
            readonly property bool focused: summary.activeFocus || description.activeFocus
            readonly property bool compact: root.width < 300
            Layout.fillWidth: true
            Layout.margins: 12
            implicitHeight: commitBox.implicitHeight + 16
            radius: 12
            color: theme.light ? Format.inputBg(theme) : Format.mix(theme.background, theme.foreground, 0.045)
            border.color: focused ? Format.tint(theme.accent, 0.75) : Format.border(theme)
            Behavior on border.color { ColorAnimation { duration: 110 } }

            ColumnLayout {
                id: commitBox
                anchors.fill: parent
                anchors.margins: 10
                anchors.topMargin: 6
                spacing: 0

                RowLayout {
                    Layout.fillWidth: true
                    spacing: 0
                    Basic.TextField {
                        id: summary
                        objectName: "summary"
                        readOnly: backend.branch === "" || backend.detached
                        onTextChanged: root.saveDraft()
                        Layout.fillWidth: true
                        implicitHeight: 38
                        leftPadding: 4
                        rightPadding: 4
                        placeholderText: qsTr("Commit summary")
                        Accessible.name: qsTr("Summary (required)")
                        font.pixelSize: Format.bodySize
                        font.weight: Font.DemiBold
                        color: Format.fg(theme)
                        placeholderTextColor: root.muted
                        selectionColor: theme.accent
                        selectedTextColor: theme.accentForeground
                        verticalAlignment: TextInput.AlignVCenter
                        background: null
                        onAccepted: root.commit()
                        Keys.onDownPressed: description.forceActiveFocus()
                    }
                    Pill {
                        visible: !message.focused && !message.compact && summary.length < 50 && (summary.length > 0 || description.length > 0)
                        text: qsTr("Draft")
                        tone: theme.accent
                    }
                    // Git's habit: a summary reads best within 72 characters.
                    Label {
                        textFormat: Text.PlainText
                        objectName: "summaryCount"
                        Layout.rightMargin: 4
                        visible: summary.length >= 50
                        text: 72 - summary.length
                        font.pixelSize: 12
                        font.bold: summary.length > 72
                        color: summary.length > 72 ? (theme.colors.red || "#f7768e") : Format.subtle(theme)
                    }
                }
                Rectangle {
                    Layout.fillWidth: true
                    Layout.bottomMargin: 8
                    implicitHeight: 1
                    color: Format.borderSubtle(theme)
                }
                // Grows with what is written, then scrolls.
                ScrollView {
                    id: descriptionScroll
                    Layout.fillWidth: true
                    Layout.preferredHeight: Math.min(160, root.height * 0.26, Math.max(48, description.implicitHeight))
                    ScrollBar.horizontal.policy: ScrollBar.AlwaysOff
                    Basic.TextArea {
                        id: description
                        objectName: "description"
                        readOnly: backend.branch === "" || backend.detached
                        onTextChanged: root.saveDraft()
                        placeholderText: qsTr("Description")
                        wrapMode: TextEdit.Wrap
                        font.pixelSize: 13
                        leftPadding: 4
                        rightPadding: 4
                        topPadding: 0
                        bottomPadding: 6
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

                Basic.AbstractButton {
                    id: commitButton
                    objectName: "commitButton"
                    readonly property bool partial: backend.includedCount > 0 && backend.includedCount < backend.changes.length
                    Layout.topMargin: 6
                    Layout.fillWidth: true
                    enabled: root.canCommit
                    focusPolicy: Qt.NoFocus
                    hoverEnabled: true
                    implicitHeight: 38
                    horizontalPadding: message.compact ? 9 : 13
                    text: backend.busy === "commit" ? qsTr("Committing…")
                        : backend.conflicts.length ? qsTr("Resolve conflicts to commit")
                        : backend.detached ? qsTr("Switch to a branch to commit")
                        : backend.branch ? qsTr("Commit to %1").arg(backend.branch) : qsTr("Commit")
                    Accessible.name: partial && enabled
                        ? qsTr("Commit %Ln files to %1", "", backend.includedCount).arg(backend.branch)
                        : text
                    ToolTip.visible: hovered
                    ToolTip.delay: 400
                    ToolTip.text: Accessible.name + "  ·  Ctrl+Enter"
                    onClicked: root.commit()

                    background: Rectangle {
                        radius: 8
                        color: !commitButton.enabled ? Format.tint(theme.accent, theme.light ? 0.09 : 0.12)
                             : commitButton.down ? Qt.darker(theme.accent, 1.12)
                             : commitButton.hovered ? Qt.lighter(theme.accent, 1.06)
                             : theme.accent
                    }
                    contentItem: Item {
                        id: commitLabel
                        readonly property color color: commitButton.enabled ? theme.accentForeground : root.muted
                        RowLayout {
                            anchors.centerIn: parent
                            width: Math.min(implicitWidth, parent.width)
                            spacing: 6
                            UiIcon {
                                name: "commit"
                                size: 17
                                color: commitLabel.color
                            }
                            Label {
                                Layout.fillWidth: true
                                textFormat: Text.PlainText
                                text: commitButton.text
                                font.pixelSize: message.compact ? 13 : 14
                                font.weight: Font.DemiBold
                                color: commitLabel.color
                                elide: Text.ElideMiddle
                            }
                        }
                    }
                }
            }
        }
    }

    // Everything at once. The same frosted menus as the toolbar's.
    ActionMenu {
        id: allMenu
        objectName: "changesMenu"
        Basic.Action {
            text: qsTr("Stash all changes")
            icon.name: "archive"
            enabled: backend.changes.length > 0 && backend.busy === ""
            onTriggered: backend.stashAll()
        }
        Basic.Action {
            text: qsTr("Discard all changes…")
            icon.name: "trash"
            enabled: backend.changes.length > 0 && backend.busy === ""
            onTriggered: root.discardAllRequested()
        }
    }

    // One file.
    ActionMenu {
        id: fileMenu
        objectName: "fileMenu"
        property int index: -1
        property string path
        property string status
        Basic.Action {
            text: qsTr("Open in editor")
            icon.name: "editor"
            enabled: fileMenu.status !== "D"
            onTriggered: backend.openChangedFile(fileMenu.path)
        }
        Basic.Action {
            text: qsTr("Discard changes…")
            icon.name: "trash"
            enabled: backend.busy === ""
            onTriggered: root.discardRequested(fileMenu.index)
        }
        Basic.Action {
            text: qsTr("Stash changes")
            icon.name: "archive"
            enabled: backend.busy === ""
            onTriggered: backend.stashChange(fileMenu.index)
        }
        Basic.MenuSeparator {
            topPadding: 4
            bottomPadding: 4
            contentItem: Rectangle {
                implicitHeight: 1
                color: Format.border(theme)
            }
        }
        Basic.Action {
            text: qsTr("Copy path")
            icon.name: "copy"
            onTriggered: backend.copyText(fileMenu.path)
        }
        Basic.Action {
            text: qsTr("Copy full path")
            icon.name: "folder"
            onTriggered: backend.copyText(backend.currentPath + "/" + fileMenu.path)
        }
    }

    // One stash.
    ActionMenu {
        id: stashMenu
        property int index: -1
        Basic.Action {
            text: qsTr("Restore")
            icon.name: "restore"
            enabled: backend.busy === ""
            onTriggered: backend.restoreStash(stashMenu.index)
        }
        Basic.Action {
            text: qsTr("Delete…")
            icon.name: "trash"
            enabled: backend.busy === ""
            onTriggered: root.dropStashRequested(stashMenu.index)
        }
    }
}
