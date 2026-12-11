import QtCore
import QtQuick
import QtQuick.Controls
import QtQuick.Controls.Material
import QtQuick.Layouts
import "Format.js" as Format

ApplicationWindow {
    id: win
    width: 1280
    height: 800
    minimumWidth: 900
    minimumHeight: 520
    visible: true
    title: backend.currentName !== "" ? backend.currentName + " — Branchyard" : "Branchyard"
    color: theme.background

    Material.theme: theme.light ? Material.Light : Material.Dark
    Material.accent: theme.accent
    Material.background: theme.background
    Material.foreground: theme.foreground

    readonly property bool rightToLeft: Qt.application.layoutDirection === Qt.RightToLeft
    readonly property color muted: theme.colors.dark_foreground || theme.foreground
    readonly property color line: theme.colors.selection || theme.background
    // 0 is Changes, 1 is History.
    property int tab: 0

    // Where the dividers were dragged to, kept for the next launch.
    Settings {
        id: layout
        location: StandardPaths.writableLocation(StandardPaths.GenericConfigLocation) + "/branchyard/layout.conf"
        category: "layout"
        property var toolbar
        property var panes
        property var commit
    }
    Component.onCompleted: {
        if (layout.toolbar)
            toolbarSplit.restoreState(layout.toolbar)
        if (layout.panes)
            mainSplit.restoreState(layout.panes)
        if (layout.commit)
            commitPane.split.restoreState(layout.commit)
    }
    onClosing: {
        layout.toolbar = toolbarSplit.saveState()
        layout.panes = mainSplit.saveState()
        layout.commit = commitPane.split.saveState()
    }

    // The open folder's main repository, and every worktree of it (the main
    // one first). The toolbar names the repository, and the worktree beside it.
    readonly property string mainPath: backend.repositoryPath !== "" ? backend.repositoryPath : backend.currentPath
    readonly property bool inWorktree: mainPath !== backend.currentPath
    readonly property var worktrees: backend.worktrees
    // Relative times ("5 minutes ago") move on once a minute, and only while
    // the window is in front; coming back to it brings them up to date.
    property double now: Date.now()
    Timer {
        interval: 60000
        repeat: true
        running: win.active
        onTriggered: win.now = Date.now()
    }
    // Coming back to the window is when files have most likely changed
    // underneath it, so that is when it looks again.
    onActiveChanged: if (active) {
        now = Date.now()
        backend.refresh()
    }

    // Bare keys are off while a text field has the keyboard.
    readonly property bool typing: activeFocusItem !== null && activeFocusItem.hasOwnProperty("cursorPosition")
    readonly property bool popupOpen: repositories.opened || worktreeList.opened || branches.opened || newBranch.opened
                                      || help.opened

    // What the third toolbar button does: none, fetch, publish, pull or push.
    readonly property string remoteAction: backend.remote === "" || backend.unborn ? "none"
                                         : backend.detached ? "fetch"
                                         : backend.upstream === "" ? "publish"
                                         : backend.behind > 0 ? "pull"
                                         : backend.ahead > 0 ? "push"
                                         : "fetch"
    function runRemoteAction() {
        if (backend.busy !== "")
            return
        if (remoteAction === "fetch")
            backend.fetch()
        else if (remoteAction === "pull")
            backend.pull()
        else if (remoteAction === "push" || remoteAction === "publish")
            backend.push()
    }

    // Git's own error, and what to do about the common ones.
    function hint(error) {
        if (error.indexOf("terminal prompts disabled") >= 0 || error.indexOf("could not read Username") >= 0)
            return qsTr("This remote asks for a username and password. Sign in once from a terminal, and Branchyard uses the saved credentials after that.")
        if (error.indexOf("Permission denied (publickey") >= 0 || error.indexOf("Host key verification failed") >= 0)
            return qsTr("SSH didn't accept your key for this remote. Check ~/.ssh/config, or connect once from a terminal to trust the host.")
        if (error.indexOf("Please tell me who you are") >= 0)
            return qsTr("Git doesn't know your name and email yet. Set them with omarchy setup git, then commit again.")
        if (error.indexOf("would be overwritten") >= 0 || error.indexOf("could not restore untracked files from stash") >= 0)
            return qsTr("Git won't overwrite your own changes to those files. Commit, stash or discard them first, then try again. A stash that couldn't be restored is kept.")
        if (error.indexOf("divergent branches") >= 0)
            return qsTr("Your branch and the remote both have new commits. Pull from a terminal with git pull --rebase or git pull --no-rebase to choose how to combine them.")
        return ""
    }

    // Indexes into backend.changes to discard; empty means all of them.
    function confirmDiscard(indexes) {
        const change = indexes.length === 1 ? backend.changes[indexes[0]] : null
        confirm.title = change ? qsTr("Discard changes?") : qsTr("Discard all changes?")
        confirm.message = change
            ? qsTr("Your changes to %1 go to the Trash, and the file goes back to how it was last committed.").arg(change.path)
            : qsTr("Your changes to %Ln files go to the Trash, and the files go back to how they were last committed.", "", backend.changes.length)
        confirm.acceptText = qsTr("Discard")
        confirm.action = () => change ? backend.discardChange(indexes[0]) : backend.discardAll()
        confirm.open()
    }
    function confirmDrop(index) {
        const stash = backend.stashes[index]
        if (!stash)
            return
        confirm.title = qsTr("Delete this stash?")
        confirm.message = qsTr("The changes in “%1” are lost for good.").arg(stash.message || qsTr("Stashed changes"))
        confirm.acceptText = qsTr("Delete")
        confirm.action = () => backend.dropStash(index)
        confirm.open()
    }

    function moveSelection(step) {
        if (tab === 0) {
            backend.selectChange(Math.max(0, Math.min(backend.changes.length - 1, backend.selectedChange + step)))
            changes.list.positionViewAtIndex(backend.selectedChange, ListView.Contain)
        } else {
            backend.selectCommit(Math.max(0, Math.min(backend.commits.length - 1, backend.selectedCommit + step)))
            history.list.positionViewAtIndex(backend.selectedCommit, ListView.Contain)
        }
    }

    Shortcut { sequences: ["F1", "Ctrl+?"]; onActivated: help.opened ? help.close() : help.open() }
    Shortcut { sequence: "Ctrl+Q"; onActivated: Qt.quit() }
    Shortcut { sequence: "Ctrl+W"; onActivated: win.close() }
    Shortcut { sequence: "Ctrl+T"; onActivated: repositories.opened ? repositories.close() : repositories.open() }
    Shortcut { sequence: "Ctrl+B"; enabled: backend.currentPath !== ""; onActivated: branches.opened ? branches.close() : branches.open() }
    Shortcut {
        sequence: "Ctrl+E"
        enabled: win.worktrees.length > 1
        onActivated: worktreeList.opened ? worktreeList.close() : worktreeList.open()
    }
    Shortcut { sequence: "Ctrl+Shift+N"; enabled: backend.currentPath !== ""; onActivated: newBranch.open() }
    Shortcut { sequence: "Ctrl+Shift+S"; enabled: backend.changes.length > 0; onActivated: backend.stashAll() }
    Shortcut {
        sequence: "Ctrl+Shift+Backspace"
        enabled: backend.changes.length > 0 && backend.busy === ""
        onActivated: win.confirmDiscard([])
    }
    Shortcut { sequence: "Ctrl+1"; onActivated: win.tab = 0 }
    Shortcut { sequence: "Ctrl+2"; onActivated: win.tab = 1 }
    Shortcut { sequence: "Ctrl+Shift+T"; enabled: backend.remote !== ""; onActivated: backend.fetch() }
    Shortcut { sequence: "Ctrl+Shift+P"; enabled: backend.upstream !== ""; onActivated: backend.pull() }
    Shortcut { sequence: "Ctrl+P"; enabled: backend.remote !== "" && !backend.unborn; onActivated: backend.push() }
    Shortcut { sequences: ["Ctrl+Return", "Ctrl+Enter"]; enabled: win.tab === 0; onActivated: changes.commit() }
    Shortcut { sequence: "F5"; onActivated: backend.refresh() }
    Shortcut { sequence: "Shift+F5"; onActivated: backend.rescan() }
    Shortcut { sequence: "Up"; enabled: !win.typing && !win.popupOpen; onActivated: win.moveSelection(-1) }
    Shortcut { sequence: "Down"; enabled: !win.typing && !win.popupOpen; onActivated: win.moveSelection(1) }
    Shortcut {
        sequence: "Space"
        enabled: !win.typing && !win.popupOpen && win.tab === 0 && backend.selectedChange >= 0
        onActivated: {
            const change = backend.changes[backend.selectedChange]
            if (change)
                backend.setIncluded(backend.selectedChange, !change.included)
        }
    }

    Item {
        anchors.fill: parent
        LayoutMirroring.enabled: win.rightToLeft
        LayoutMirroring.childrenInherit: true

        ColumnLayout {
            anchors.fill: parent
            spacing: 0

            // The toolbar: repository, worktree, branch, and the remote.
            Rectangle {
                id: toolbar
                Layout.fillWidth: true
                Layout.preferredHeight: 56
                color: theme.colors.dark_background || theme.background

                // Drag the lines between the buttons to resize them.
                SplitView {
                    id: toolbarSplit
                    objectName: "toolbarSplit"
                    anchors.fill: parent
                    orientation: Qt.Horizontal
                    handle: PaneHandle {}

                    ToolbarButton {
                        id: repositoryButton
                        objectName: "repositoryButton"
                        SplitView.preferredWidth: 280
                        SplitView.minimumWidth: 160
                        glyph: "\uf401"
                        caption: qsTr("Current repository")
                        value: win.mainPath !== "" ? Format.base(win.mainPath)
                             : backend.scanning ? qsTr("Looking…") : qsTr("None")
                        open: repositories.opened
                        onClicked: repositories.opened ? repositories.close() : repositories.open()
                    }
                    ToolbarButton {
                        id: worktreeButton
                        objectName: "worktreeButton"
                        visible: win.worktrees.length > 1
                        SplitView.preferredWidth: 230
                        SplitView.minimumWidth: 140
                        glyph: "\uf413"
                        caption: qsTr("Current worktree")
                        value: win.inWorktree ? backend.currentName : qsTr("Main worktree")
                        open: worktreeList.opened
                        onClicked: worktreeList.opened ? worktreeList.close() : worktreeList.open()
                    }
                    ToolbarButton {
                        id: branchButton
                        objectName: "branchButton"
                        SplitView.preferredWidth: 260
                        SplitView.minimumWidth: 150
                        enabled: backend.currentPath !== ""
                        glyph: "\ue725"
                        caption: qsTr("Current branch")
                        value: backend.detached ? qsTr("Detached HEAD") : backend.branch
                        open: branches.opened
                        onClicked: branches.opened ? branches.close() : branches.open()
                    }
                    ToolbarButton {
                        objectName: "remoteButton"
                        SplitView.preferredWidth: 240
                        SplitView.minimumWidth: 150
                        enabled: win.remoteAction !== "none"
                        dropdown: false
                        glyph: win.remoteAction === "push" || win.remoteAction === "publish" ? "↑"
                             : win.remoteAction === "pull" ? "↓" : "\uf46a"
                        value: {
                            let remote = backend.remote
                            if (backend.busy === "fetch") return qsTr("Fetching %1…").arg(remote)
                            if (backend.busy === "pull") return qsTr("Pulling %1…").arg(remote)
                            if (backend.busy === "push") return qsTr("Pushing to %1…").arg(remote)
                            switch (win.remoteAction) {
                            case "none": return qsTr("No remote")
                            case "publish": return qsTr("Publish branch")
                            case "pull": return qsTr("Pull %1").arg(remote) + "  ↓" + backend.behind
                                                + (backend.ahead > 0 ? " ↑" + backend.ahead : "")
                            case "push": return qsTr("Push %1").arg(remote) + "  ↑" + backend.ahead
                            default: return qsTr("Fetch %1").arg(remote)
                            }
                        }
                        caption: win.remoteAction === "none" ? (backend.unborn ? qsTr("Nothing to push yet") : qsTr("This repository has no remote"))
                                 : win.remoteAction === "publish" ? qsTr("Push this branch to %1").arg(backend.remote)
                                 : backend.lastFetched > 0 ? qsTr("Last fetched %1").arg(Format.relative(backend.lastFetched / 1000, win.now, translator.language))
                                 : qsTr("Never fetched")
                        onClicked: win.runRemoteAction()
                    }
                    Item { SplitView.fillWidth: true }
                }
                Rectangle {
                    anchors.bottom: parent.bottom
                    width: parent.width
                    height: 1
                    color: win.line
                }
            }

            // Drag the line between the two sides to resize them.
            SplitView {
                id: mainSplit
                objectName: "mainSplit"
                Layout.fillWidth: true
                Layout.fillHeight: true
                orientation: Qt.Horizontal
                handle: PaneHandle {}

                // Left: the Changes and History tabs.
                Rectangle {
                    objectName: "leftPane"
                    SplitView.preferredWidth: 340
                    SplitView.minimumWidth: 260
                    SplitView.maximumWidth: 640
                    color: theme.background

                    ColumnLayout {
                        anchors.fill: parent
                        spacing: 0

                        TabBar {
                            id: tabs
                            objectName: "tabs"
                            Layout.fillWidth: true
                            currentIndex: win.tab
                            onCurrentIndexChanged: win.tab = currentIndex
                            Material.background: theme.background
                            TabButton {
                                text: backend.changes.length > 0 ? qsTr("Changes (%1)").arg(backend.changes.length) : qsTr("Changes")
                                focusPolicy: Qt.NoFocus
                            }
                            TabButton {
                                text: qsTr("History")
                                focusPolicy: Qt.NoFocus
                            }
                        }
                        StackLayout {
                            Layout.fillWidth: true
                            Layout.fillHeight: true
                            currentIndex: win.tab
                            ChangesPane {
                                id: changes
                                now: win.now
                                onDiscardRequested: index => win.confirmDiscard([index])
                                onDiscardAllRequested: win.confirmDiscard([])
                                onDropStashRequested: index => win.confirmDrop(index)
                            }
                            HistoryList { id: history; now: win.now }
                        }
                    }
                }

                // Right: the selected file's diff, the selected stash, or the
                // selected commit.
                StackLayout {
                    SplitView.fillWidth: true
                    SplitView.minimumWidth: 360
                    currentIndex: win.tab === 1 ? 1 : backend.selectedStash >= 0 ? 2 : 0

                    Item {
                        DiffView {
                            anchors.fill: parent
                            visible: backend.changes.length > 0
                            lines: backend.diff
                            note: backend.diffNote
                            readonly property var change: backend.changes[backend.selectedChange]
                            path: change ? change.path : ""
                            oldPath: change ? change.oldPath : ""
                            status: change ? change.status : ""
                        }
                        // Nothing changed: say so, and offer what comes next.
                        ColumnLayout {
                            objectName: "noChanges"
                            anchors.centerIn: parent
                            width: Math.min(parent.width - 64, 520)
                            visible: backend.changes.length === 0
                            spacing: 14
                            Label {
                                Layout.alignment: Qt.AlignHCenter
                                text: backend.currentPath === "" ? "\uf401" : "\uf058"
                                font.family: "JetBrainsMono Nerd Font"
                                font.pixelSize: 44
                                color: win.muted
                                opacity: 0.6
                            }
                            Label {
                                Layout.fillWidth: true
                                horizontalAlignment: Text.AlignHCenter
                                text: backend.currentPath === "" ? qsTr("Pick a repository to start") : qsTr("No local changes")
                                font.pixelSize: 22
                                font.bold: true
                                wrapMode: Text.Wrap
                            }
                            Label {
                                Layout.fillWidth: true
                                horizontalAlignment: Text.AlignHCenter
                                visible: backend.currentPath !== ""
                                wrapMode: Text.Wrap
                                color: win.muted
                                text: win.remoteAction === "push" ? qsTr("You have %Ln commits that %1 doesn't have yet.", "", backend.ahead).arg(backend.remote)
                                    : win.remoteAction === "pull" ? qsTr("%1 has %Ln commits you don't have yet.", "", backend.behind).arg(backend.remote)
                                    : win.remoteAction === "publish" ? qsTr("This branch isn't on %1 yet.").arg(backend.remote)
                                    : win.remoteAction === "none" ? qsTr("There's nothing to commit.")
                                    : qsTr("Everything is committed and up to date with %1.").arg(backend.remote)
                            }
                            Button {
                                id: suggestion
                                Layout.alignment: Qt.AlignHCenter
                                visible: backend.currentPath !== "" && win.remoteAction !== "none"
                                enabled: backend.busy === ""
                                highlighted: win.remoteAction !== "fetch"
                                focusPolicy: Qt.NoFocus
                                Material.roundedScale: theme.radius
                                text: win.remoteAction === "push" ? qsTr("Push %1").arg(backend.remote)
                                    : win.remoteAction === "pull" ? qsTr("Pull %1").arg(backend.remote)
                                    : win.remoteAction === "publish" ? qsTr("Publish branch")
                                    : qsTr("Fetch %1").arg(backend.remote)
                                onClicked: win.runRemoteAction()
                                contentItem: Label {
                                    text: suggestion.text
                                    font: suggestion.font
                                    color: suggestion.highlighted ? theme.accentForeground : theme.foreground
                                    horizontalAlignment: Text.AlignHCenter
                                    verticalAlignment: Text.AlignVCenter
                                }
                            }
                            Button {
                                Layout.alignment: Qt.AlignHCenter
                                visible: backend.currentPath === ""
                                text: qsTr("Choose a repository")
                                focusPolicy: Qt.NoFocus
                                Material.roundedScale: theme.radius
                                onClicked: repositories.open()
                            }
                        }
                    }
                    CommitPane { id: commitPane; now: win.now }
                    CommitPane {
                        id: stashPane
                        objectName: "stashPane"
                        stash: true
                        now: win.now
                        onRestoreRequested: backend.restoreStash(backend.selectedStash)
                        onDropRequested: win.confirmDrop(backend.selectedStash)
                    }
                }
            }

            // What went wrong, in git's words, until it is dismissed.
            Rectangle {
                objectName: "errorBar"
                Layout.fillWidth: true
                Layout.preferredHeight: errorContent.implicitHeight + 20
                visible: backend.error !== ""
                readonly property color tone: theme.colors.red || "#f7768e"
                color: Qt.rgba(tone.r, tone.g, tone.b, 0.16)

                RowLayout {
                    id: errorContent
                    anchors.fill: parent
                    anchors.margins: 10
                    anchors.leftMargin: 16
                    spacing: 12
                    ColumnLayout {
                        Layout.fillWidth: true
                        spacing: 4
                        Label {
                            Layout.fillWidth: true
                            visible: text !== ""
                            text: win.hint(backend.error)
                            font.bold: true
                            wrapMode: Text.Wrap
                        }
                        Label {
                            Layout.fillWidth: true
                            text: backend.error
                            font.family: "monospace"
                            font.pixelSize: 12
                            wrapMode: Text.Wrap
                            maximumLineCount: 6
                            elide: Text.ElideRight
                        }
                    }
                    Button {
                        flat: true
                        text: qsTr("Dismiss")
                        focusPolicy: Qt.NoFocus
                        Material.roundedScale: theme.radius
                        onClicked: backend.clearError()
                    }
                }
            }
        }
    }

    // Each dropdown hangs from its toolbar button, and stays on screen.
    function dropX(button, width) {
        const x = rightToLeft ? button.x + button.width - width : button.x
        return Math.max(4, Math.min(x, win.width - width - 4))
    }

    RepositoryPopup {
        id: repositories
        objectName: "repositories"
        mainPath: win.mainPath
        x: win.dropX(repositoryButton, width)
        y: toolbar.height + 4
        width: 440
        height: Math.min(660, win.height - toolbar.height - 16)
    }

    WorktreePopup {
        id: worktreeList
        objectName: "worktrees"
        worktrees: win.worktrees
        x: win.dropX(worktreeButton, width)
        y: toolbar.height + 4
        width: 420
    }

    BranchPopup {
        id: branches
        objectName: "branches"
        x: win.dropX(branchButton, width)
        y: toolbar.height + 4
        width: 480
        height: Math.min(560, win.height - toolbar.height - 16)
        onNewBranchRequested: newBranch.open()
    }

    Dialog {
        id: newBranch
        objectName: "newBranch"
        anchors.centerIn: Overlay.overlay
        modal: true
        title: qsTr("New branch")
        Material.roundedScale: theme.radius
        background: PopupFrame {}
        onOpened: {
            branchName.text = ""
            branchName.forceActiveFocus()
        }
        onAccepted: backend.createBranch(branchName.text)

        ColumnLayout {
            implicitWidth: 380
            spacing: 6
            LayoutMirroring.enabled: win.rightToLeft
            LayoutMirroring.childrenInherit: true
            InputField {
                id: branchName
                objectName: "branchName"
                Layout.fillWidth: true
                placeholderText: qsTr("Name")
                onAccepted: if (text.trim() !== "") newBranch.accept()
            }
            Label {
                Layout.fillWidth: true
                text: qsTr("Starts from %1, and switches to it.").arg(backend.detached ? "HEAD" : backend.branch)
                color: win.muted
                wrapMode: Text.Wrap
                font.pixelSize: 12
            }
        }
        footer: DialogButtonBox {
            LayoutMirroring.enabled: win.rightToLeft
            LayoutMirroring.childrenInherit: true
            background: null
            Button {
                text: qsTr("Cancel")
                flat: true
                DialogButtonBox.buttonRole: DialogButtonBox.RejectRole
                Material.roundedScale: theme.radius
            }
            Button {
                text: qsTr("Create branch")
                flat: true
                enabled: branchName.text.trim() !== ""
                DialogButtonBox.buttonRole: DialogButtonBox.AcceptRole
                Material.roundedScale: theme.radius
            }
        }
    }

    // Asks before something that can't simply be undone. Escape says no.
    Dialog {
        id: confirm
        objectName: "confirm"
        property string message
        property string acceptText
        property var action: null
        anchors.centerIn: Overlay.overlay
        width: Math.min(460, win.width - 48)
        modal: true
        focus: true
        Material.roundedScale: theme.radius
        background: PopupFrame {}
        onAccepted: if (action) action()
        onClosed: action = null

        Label {
            LayoutMirroring.enabled: win.rightToLeft
            width: confirm.availableWidth
            text: confirm.message
            wrapMode: Text.Wrap
            color: win.muted
        }
        footer: DialogButtonBox {
            LayoutMirroring.enabled: win.rightToLeft
            LayoutMirroring.childrenInherit: true
            background: null
            Button {
                text: qsTr("Cancel")
                flat: true
                DialogButtonBox.buttonRole: DialogButtonBox.RejectRole
                Material.roundedScale: theme.radius
            }
            Button {
                objectName: "confirmAccept"
                text: confirm.acceptText
                flat: true
                Material.foreground: theme.colors.red || theme.accent
                DialogButtonBox.buttonRole: DialogButtonBox.AcceptRole
                Material.roundedScale: theme.radius
            }
        }
    }

    Popup {
        id: help
        objectName: "help"
        anchors.centerIn: Overlay.overlay
        modal: true
        focus: true
        padding: 24
        background: PopupFrame {}

        ColumnLayout {
            spacing: 8
            LayoutMirroring.enabled: win.rightToLeft
            LayoutMirroring.childrenInherit: true

            Repeater {
                model: [
                    { keys: "Ctrl+T", action: qsTr("Choose a repository") },
                    { keys: "Ctrl+B", action: qsTr("Choose a branch") },
                    { keys: "Ctrl+E", action: qsTr("Choose a worktree") },
                    { keys: "Ctrl+Shift+N", action: qsTr("New branch") },
                    { keys: "Ctrl+1 / Ctrl+2", action: qsTr("Changes / History") },
                    { keys: "↑ ↓", action: qsTr("Move through files or commits") },
                    { keys: "Space", action: qsTr("Tick or untick the file for the commit") },
                    { keys: "Ctrl+Enter", action: qsTr("Commit") },
                    { keys: "Ctrl+Shift+S", action: qsTr("Stash all changes") },
                    { keys: "Ctrl+Shift+⌫", action: qsTr("Discard all changes") },
                    { keys: "Ctrl+Shift+T", action: qsTr("Fetch") },
                    { keys: "Ctrl+Shift+P", action: qsTr("Pull") },
                    { keys: "Ctrl+P", action: qsTr("Push") },
                    { keys: "F5", action: qsTr("Refresh") },
                    { keys: "Shift+F5", action: qsTr("Look for repositories again") },
                    { keys: "F1", action: qsTr("Show or hide the shortcuts") },
                    { keys: "Ctrl+Q", action: qsTr("Quit") }
                ]
                delegate: RowLayout {
                    required property var modelData
                    spacing: 24

                    Label {
                        Layout.preferredWidth: 130
                        text: modelData.keys
                        color: theme.accent
                        font.bold: true
                    }
                    Label { text: modelData.action }
                }
            }
        }
    }
}
