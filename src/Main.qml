import QtCore
import QtQuick
import QtQuick.Controls
import QtQuick.Controls.Material
import QtQuick.Controls.Basic as Basic
import QtQuick.Layouts
import "Format.js" as Format

ApplicationWindow {
    id: win
    width: 1280
    height: 800
    minimumWidth: 720
    minimumHeight: 520
    visible: true
    title: backend.currentName !== "" ? backend.currentName + " — Cleartree" : "Cleartree"
    color: theme.background
    font.family: Format.uiFamily
    font.pixelSize: 14

    Material.theme: theme.light ? Material.Light : Material.Dark
    Material.accent: theme.accent
    Material.background: theme.background
    Material.foreground: theme.foreground

    readonly property bool rightToLeft: Qt.application.layoutDirection === Qt.RightToLeft
    readonly property color muted: Format.muted(theme)
    readonly property color line: Format.border(theme)
    // 0 is Changes, 1 is History.
    property int tab: 0

    // Where the dividers were dragged to, kept for the next launch.
    Settings {
        id: layout
        location: StandardPaths.writableLocation(StandardPaths.GenericConfigLocation) + "/cleartree/layout.conf"
        category: "layout"
        property var toolbar
        property var panes
        property var commit
    }
    Component.onCompleted: {
        welcomeIfNeeded()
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
    // Window shortcuts aren't blocked by Qt's modal dialogs, so bare keys and
    // Ctrl+F / Ctrl+P check this before acting on the window behind them.
    readonly property bool popupOpen: repositories.opened || worktreeList.opened || branches.opened || newBranch.opened
                                      || help.opened || repositoryMenu.visible || branchMenu.visible
                                      || settings.visible || welcome.visible || confirm.visible || pushError.visible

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
            confirmPush()
    }

    // Ctrl+P always requests a push, even when the toolbar offers Fetch or Pull.
    readonly property bool canPush: !pushError.visible && backend.busy === "" && backend.remote !== ""
                                    && backend.branch !== "" && !backend.detached && !backend.unborn
    function confirmPush() {
        if (!canPush || confirm.visible)
            return
        const publish = backend.upstream === ""
        confirm.pushTarget = { path: backend.currentPath, branch: backend.branch, remote: backend.remote,
                               upstream: backend.upstream, ahead: backend.ahead }
        confirm.title = publish ? qsTr("Publish branch?") : qsTr("Push commits?")
        confirm.message = publish
            ? qsTr("Publish “%1” to “%2” and track the remote branch.").arg(backend.branch).arg(backend.remote)
            : backend.ahead > 0
                ? qsTr("“%1” is %Ln commits ahead of “%2”.", "", backend.ahead).arg(backend.branch).arg(backend.upstream)
                : qsTr("“%1” tracks “%2”.").arg(backend.branch).arg(backend.upstream)
        confirm.acceptText = publish ? qsTr("Publish branch") : qsTr("Push")
        confirm.action = () => backend.push()
        confirm.open()
    }

    // Git's own error, and what to do about the common ones.
    function hint(error) {
        if (error.indexOf("terminal prompts disabled") >= 0 || error.indexOf("could not read Username") >= 0)
            return qsTr("This remote asks for a username and password. Sign in once from a terminal, and Cleartree uses the saved credentials after that.")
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
        if (confirm.visible)
            return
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
        if (confirm.visible)
            return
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
            history.move(step)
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
    Shortcut { sequence: "Ctrl+,"; onActivated: settings.opened ? settings.close() : settings.open() }
    Shortcut {
        sequence: "Ctrl+F"
        enabled: !win.popupOpen && backend.currentPath !== ""
        onActivated: {
            win.tab = 1
            history.focusSearch()
        }
    }
    Shortcut { sequence: "Ctrl+1"; onActivated: win.tab = 0 }
    Shortcut { sequence: "Ctrl+2"; onActivated: win.tab = 1 }
    Shortcut { sequence: "Ctrl+Shift+T"; enabled: backend.remote !== ""; onActivated: backend.fetch() }
    Shortcut { sequence: "Ctrl+Shift+P"; enabled: backend.upstream !== ""; onActivated: backend.pull() }
    Shortcut { sequence: "Ctrl+P"; enabled: win.canPush && !win.popupOpen; onActivated: win.confirmPush() }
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

    Rectangle {
        id: workspace
        color: theme.background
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
                Layout.preferredHeight: 62
                color: Format.chrome(theme)

                // Drag the lines between the buttons to resize them.
                SplitView {
                    id: toolbarSplit
                    objectName: "toolbarSplit"
                    anchors.left: parent.left
                    anchors.top: parent.top
                    anchors.bottom: parent.bottom
                    anchors.right: settingsButton.left
                    orientation: Qt.Horizontal
                    handle: PaneHandle { inset: 15 }

                    ToolbarButton {
                        id: repositoryButton
                        objectName: "repositoryButton"
                        implicitWidth: Math.min(280, Math.round(toolbarSplit.width * (worktreeButton.visible ? 0.27 : 0.34)))
                        SplitView.minimumWidth: 160
                        iconName: "repository"
                        caption: qsTr("Current repository")
                        value: win.mainPath !== "" ? Format.base(win.mainPath)
                             : backend.scanning ? qsTr("Looking…") : qsTr("None")
                        open: repositories.opened
                        onContextRequested: if (backend.currentPath) repositoryMenu.showFolder(backend.currentPath, repositoryButton)
                        onClicked: repositories.opened ? repositories.close() : repositories.open()
                    }
                    ToolbarButton {
                        id: worktreeButton
                        objectName: "worktreeButton"
                        visible: win.worktrees.length > 1
                        implicitWidth: Math.min(230, Math.round(toolbarSplit.width * 0.24))
                        SplitView.minimumWidth: 140
                        iconName: "folder"
                        caption: qsTr("Current worktree")
                        value: win.inWorktree ? backend.currentName : qsTr("Main worktree")
                        open: worktreeList.opened
                        onContextRequested: repositoryMenu.showFolder(backend.currentPath, worktreeButton)
                        onClicked: worktreeList.opened ? worktreeList.close() : worktreeList.open()
                    }
                    ToolbarButton {
                        id: branchButton
                        objectName: "branchButton"
                        implicitWidth: Math.min(260, Math.round(toolbarSplit.width * (worktreeButton.visible ? 0.25 : 0.32)))
                        SplitView.minimumWidth: 150
                        enabled: backend.currentPath !== ""
                        iconName: "branch"
                        caption: qsTr("Current branch")
                        value: backend.detached ? qsTr("Detached HEAD") : backend.branch
                        open: branches.opened
                        onContextRequested: if (backend.branch) branchMenu.popup(win.dropX(branchButton, branchMenu.width), toolbar.height + 4)
                        onClicked: branches.opened ? branches.close() : branches.open()
                    }
                    ToolbarButton {
                        objectName: "remoteButton"
                        SplitView.preferredWidth: 250
                        SplitView.minimumWidth: 150
                        enabled: win.remoteAction !== "none"
                        dropdown: false
                        behind: backend.busy === "" && win.remoteAction === "pull" ? backend.behind : 0
                        ahead: backend.busy === "" && (win.remoteAction === "pull" || win.remoteAction === "push") ? backend.ahead : 0
                        iconName: win.remoteAction === "push" || win.remoteAction === "publish" ? "up"
                                : win.remoteAction === "pull" ? "down" : "refresh"
                        value: {
                            let remote = backend.remote
                            if (backend.busy === "fetch") return qsTr("Fetching %1…").arg(remote)
                            if (backend.busy === "pull") return qsTr("Pulling %1…").arg(remote)
                            if (backend.busy === "push") return qsTr("Pushing to %1…").arg(remote)
                            switch (win.remoteAction) {
                            case "none": return qsTr("No remote")
                            case "publish": return qsTr("Publish branch")
                            case "pull": return qsTr("Pull %1").arg(remote)
                            case "push": return qsTr("Push %1").arg(remote)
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
                // Settings, at the far end of the toolbar.
                Rectangle {
                    id: settingsButton
                    objectName: "settingsButton"
                    anchors.right: parent.right
                    anchors.top: parent.top
                    anchors.bottom: parent.bottom
                    width: toolbar.height
                    color: Format.tint(theme.foreground, settings.opened || settingsArea.containsMouse ? 0.06 : 0)
                    Behavior on color { ColorAnimation { duration: 110 } }

                    Rectangle {
                        anchors.left: parent.left
                        anchors.verticalCenter: parent.verticalCenter
                        width: 1
                        height: parent.height - 30
                        color: win.line
                    }
                    Label {
                        textFormat: Text.PlainText
                        anchors.centerIn: parent
                        text: "\uf423"
                        font.family: "JetBrainsMono Nerd Font"
                        font.pixelSize: 17
                        color: settings.opened || settingsArea.containsMouse ? theme.accent : Format.muted(theme)
                    }
                    MouseArea {
                        id: settingsArea
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        ToolTip.visible: containsMouse && !win.popupOpen
                        ToolTip.delay: 500
                        ToolTip.text: qsTr("Settings")
                        onClicked: settings.open()
                    }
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
                    id: leftPane
                    objectName: "leftPane"
                    implicitWidth: Math.round(Math.max(280, Math.min(360, mainSplit.width * 0.285)))
                    SplitView.minimumWidth: 260
                    SplitView.maximumWidth: Math.min(640, mainSplit.width - detail.SplitView.minimumWidth - 1)
                    color: theme.background

                    ColumnLayout {
                        anchors.fill: parent
                        spacing: 0

                        component ViewTab: Basic.TabButton {
                            id: viewTab
                            implicitHeight: 46
                            focusPolicy: Qt.NoFocus
                            hoverEnabled: true
                            background: Rectangle {
                                color: viewTab.hovered && !viewTab.checked ? Format.hover(theme) : "transparent"
                                Rectangle {
                                    visible: viewTab.checked
                                    anchors.bottom: parent.bottom
                                    width: parent.width
                                    height: 2
                                    color: theme.accent
                                }
                            }
                        }

                        Basic.TabBar {
                            id: tabs
                            objectName: "tabs"
                            Layout.fillWidth: true
                            Layout.preferredHeight: 46
                            currentIndex: win.tab
                            onCurrentIndexChanged: win.tab = currentIndex
                            background: Rectangle {
                                color: Format.panel(theme)
                                Rectangle {
                                    anchors.bottom: parent.bottom
                                    width: parent.width
                                    height: 1
                                    color: win.line
                                }
                            }
                            ViewTab {
                                id: changesTab
                                contentItem: Item {
                                    implicitWidth: changesRow.implicitWidth
                                    implicitHeight: changesRow.implicitHeight
                                    Row {
                                        id: changesRow
                                        spacing: 6
                                        anchors.centerIn: parent
                                        Label {
                                            textFormat: Text.PlainText
                                            anchors.verticalCenter: parent.verticalCenter
                                            text: qsTr("Changes")
                                            font.pixelSize: 14
                                            font.weight: changesTab.checked ? Font.DemiBold : Font.Medium
                                            color: changesTab.checked ? Format.fg(theme) : win.muted
                                        }
                                        Pill {
                                            anchors.verticalCenter: parent.verticalCenter
                                            visible: backend.changes.length > 0
                                            text: String(backend.changes.length)
                                            tone: changesTab.checked ? theme.accent : win.muted
                                        }
                                    }
                                }
                            }
                            ViewTab {
                                id: historyTab
                                contentItem: Label {
                                    textFormat: Text.PlainText
                                    text: qsTr("History")
                                    font.pixelSize: 14
                                    font.weight: historyTab.checked ? Font.DemiBold : Font.Medium
                                    color: historyTab.checked ? Format.fg(theme) : win.muted
                                    horizontalAlignment: Text.AlignHCenter
                                    verticalAlignment: Text.AlignVCenter
                                }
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
                    id: detail
                    SplitView.fillWidth: true
                    SplitView.minimumWidth: currentIndex === 0 ? 360
                        : Math.min(commitPane.preferredMinimumWidth, mainSplit.width - leftPane.SplitView.minimumWidth - 1)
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
                            id: noChanges
                            objectName: "noChanges"
                            anchors.centerIn: parent
                            anchors.verticalCenterOffset: -24
                            width: Math.min(parent.width - 64, 420)
                            visible: backend.changes.length === 0
                            spacing: 0

                            readonly property bool noRepo: backend.currentPath === ""
                            readonly property bool remoteBusy: backend.busy === "fetch" || backend.busy === "pull" || backend.busy === "push"
                            // Something to send or take: the state worth an accent.
                            readonly property bool pending: win.remoteAction === "push" || win.remoteAction === "pull" || win.remoteAction === "publish"
                            readonly property string shortcut: win.remoteAction === "fetch" ? "Ctrl+Shift+T"
                                                             : win.remoteAction === "pull" ? "Ctrl+Shift+P"
                                                             : "Ctrl+P"

                            Label {
                                textFormat: Text.PlainText
                                Layout.alignment: Qt.AlignHCenter
                                text: noChanges.noRepo ? "\uf401"
                                    : win.remoteAction === "push" || win.remoteAction === "publish" ? "\uf40a"
                                    : win.remoteAction === "pull" ? "\uf409"
                                    : "\uf42e"
                                font.family: "JetBrainsMono Nerd Font"
                                font.pixelSize: 40
                                color: noChanges.pending ? theme.accent : Format.subtle(theme)
                            }
                            Label {
                                textFormat: Text.PlainText
                                Layout.fillWidth: true
                                Layout.topMargin: 18
                                horizontalAlignment: Text.AlignHCenter
                                text: noChanges.noRepo ? qsTr("Pick a repository to start") : qsTr("No local changes")
                                font.pixelSize: 19
                                font.weight: Font.DemiBold
                                color: Format.fg(theme)
                                wrapMode: Text.Wrap
                            }
                            Label {
                                textFormat: Text.PlainText
                                Layout.fillWidth: true
                                Layout.topMargin: 6
                                horizontalAlignment: Text.AlignHCenter
                                visible: !noChanges.noRepo
                                wrapMode: Text.Wrap
                                font.pixelSize: 14
                                lineHeight: 1.15
                                color: win.muted
                                text: win.remoteAction === "push" ? qsTr("You have %Ln commits that %1 doesn't have yet.", "", backend.ahead).arg(backend.remote)
                                    : win.remoteAction === "pull" ? qsTr("%1 has %Ln commits you don't have yet.", "", backend.behind).arg(backend.remote)
                                    : win.remoteAction === "publish" ? qsTr("This branch isn't on %1 yet.").arg(backend.remote)
                                    : win.remoteAction === "none" ? qsTr("There's nothing to commit.")
                                    : qsTr("Everything is committed and up to date with %1.").arg(backend.remote)
                            }
                            ActionButton {
                                id: suggestion
                                objectName: "suggestion"
                                Layout.alignment: Qt.AlignHCenter
                                Layout.topMargin: 22
                                visible: !noChanges.noRepo && win.remoteAction !== "none"
                                enabled: backend.busy === ""
                                busy: noChanges.remoteBusy
                                primary: noChanges.pending
                                glyph: noChanges.remoteBusy || win.remoteAction === "fetch" ? "\uf46a"
                                     : win.remoteAction === "pull" ? "↓" : "↑"
                                text: backend.busy === "fetch" ? qsTr("Fetching %1…").arg(backend.remote)
                                    : backend.busy === "pull" ? qsTr("Pulling %1…").arg(backend.remote)
                                    : backend.busy === "push" ? qsTr("Pushing to %1…").arg(backend.remote)
                                    : win.remoteAction === "push" ? qsTr("Push %1").arg(backend.remote)
                                    : win.remoteAction === "pull" ? qsTr("Pull %1").arg(backend.remote)
                                    : win.remoteAction === "publish" ? qsTr("Publish branch")
                                    : qsTr("Fetch %1").arg(backend.remote)
                                onClicked: win.runRemoteAction()
                            }
                            // The same thing from the keyboard.
                            Row {
                                Layout.alignment: Qt.AlignHCenter
                                Layout.topMargin: 12
                                visible: suggestion.visible && !noChanges.remoteBusy
                                spacing: 4
                                Repeater {
                                    model: noChanges.shortcut.split("+")
                                    Rectangle {
                                        required property string modelData
                                        implicitWidth: Math.max(20, key.implicitWidth + 10)
                                        implicitHeight: 20
                                        radius: Math.min(4, theme.radius)
                                        color: "transparent"
                                        border.width: 1
                                        border.color: Format.border(theme)
                                        Label {
                                            id: key
                                            textFormat: Text.PlainText
                                            anchors.centerIn: parent
                                            text: parent.modelData
                                            font.pixelSize: 11
                                            color: Format.subtle(theme)
                                        }
                                    }
                                }
                            }
                            ActionButton {
                                Layout.alignment: Qt.AlignHCenter
                                Layout.topMargin: 22
                                visible: noChanges.noRepo
                                primary: true
                                glyph: "\uf401"
                                text: qsTr("Choose a repository")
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
                color: Format.tint(tone, theme.light ? 0.12 : 0.14)

                Rectangle {
                    anchors.top: parent.top
                    width: parent.width
                    height: 1
                    color: Format.tint(parent.tone, 0.45)
                }
                Rectangle {
                    anchors.left: parent.left
                    width: 3
                    height: parent.height
                    color: parent.tone
                }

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
                            textFormat: Text.PlainText
                            Layout.fillWidth: true
                            visible: text !== ""
                            text: win.hint(backend.error)
                            font.bold: true
                            font.pixelSize: 14
                            color: Format.fg(theme)
                            wrapMode: Text.Wrap
                        }
                        Label {
                            textFormat: Text.PlainText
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

    ActionMenu {
        id: repositoryMenu
        objectName: "repositoryActions"
        parent: workspace
        property string folder
        property bool fromList: false
        function showFolder(path, button) {
            fromList = false
            folder = path
            popup(win.dropX(button, width), toolbar.height + 4)
        }
        function showForRow(path, rowY) {
            fromList = true
            folder = path
            const edge = win.rightToLeft ? repositories.x - width - 6
                                         : repositories.x + repositories.width + 6
            popup(edge, Math.min(rowY, win.height - height - margins))
        }
        Basic.MenuItem {
            enabled: false
            implicitHeight: 30
            horizontalPadding: 10
            background: null
            contentItem: Label {
                textFormat: Text.PlainText
                text: Format.base(repositoryMenu.folder)
                elide: Text.ElideMiddle
                color: win.muted
                font.pixelSize: 12
                font.weight: Font.DemiBold
                verticalAlignment: Text.AlignVCenter
            }
        }
        Basic.Action {
            text: qsTr("Open in editor")
            icon.name: "editor"
            onTriggered: backend.openInEditor(repositoryMenu.folder)
        }
        Basic.Action {
            text: qsTr("Open in terminal")
            icon.name: "terminal"
            onTriggered: backend.openInTerminal(repositoryMenu.folder)
        }
        Basic.Action {
            text: qsTr("Copy repository path")
            icon.name: "copy"
            onTriggered: backend.copyText(repositoryMenu.folder)
        }
    }
    ActionMenu {
        id: branchMenu
        objectName: "branchActions"
        parent: workspace
        Basic.Action {
            text: qsTr("Copy branch name")
            icon.name: "copy"
            onTriggered: backend.copyText(backend.branch)
        }
    }
    Rectangle {
        parent: Overlay.overlay
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.bottom: parent.bottom
        anchors.bottomMargin: 24
        width: copiedLabel.implicitWidth + 32
        height: 36
        radius: 10
        color: Format.panel(theme)
        border.color: Format.inputBorder(theme)
        visible: copiedTimer.running
        z: 1000
        Label {
            id: copiedLabel
            textFormat: Text.PlainText
            anchors.centerIn: parent
            text: qsTr("Copied to clipboard")
            font.pixelSize: 13
            color: Format.fg(theme)
        }
        Timer { id: copiedTimer; interval: 1400 }
        Connections {
            target: backend
            function onCopied() { copiedTimer.restart() }
        }
    }

    RepositoryPopup {
        parent: workspace
        id: repositories
        objectName: "repositories"
        mainPath: win.mainPath
        actionsOpen: repositoryMenu.visible && repositoryMenu.fromList
        onActionsRequested: (path, rowY) => repositoryMenu.showForRow(path, rowY)
        onAboutToHide: if (actionsOpen) repositoryMenu.close()
        x: win.dropX(repositoryButton, width)
        y: toolbar.height + 4
        width: 440
        height: Math.min(660, win.height - toolbar.height - 16)
    }

    WorktreePopup {
        parent: workspace
        id: worktreeList
        objectName: "worktrees"
        worktrees: win.worktrees
        x: win.dropX(worktreeButton, width)
        y: toolbar.height + 4
        width: 420
    }

    BranchPopup {
        parent: workspace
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
        Overlay.modal: Rectangle { color: Format.scrim(theme) }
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
                textFormat: Text.PlainText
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

    SettingsDialog {
        parent: workspace
        id: settings
        objectName: "settings"
        anchors.centerIn: Overlay.overlay
        width: Math.min(520, win.width - 48)
        onClosed: win.welcomeIfNeeded()
    }

    // Asks for a folder to search while there is none: on the first run, and
    // once Settings closes after the last one was removed.
    WelcomeDialog {
        parent: workspace
        id: welcome
        objectName: "welcome"
        anchors.centerIn: Overlay.overlay
        width: Math.min(500, win.width - 48)
    }
    function welcomeIfNeeded() {
        if (backend.roots.length === 0 && !settings.visible)
            welcome.open()
        else if (backend.roots.length > 0)
            welcome.close()
    }
    Connections {
        target: backend
        function onRootsChanged() { win.welcomeIfNeeded() }
    }

    component DialogAction: Button {
        id: button
        property bool outlined: true
        flat: true
        Material.foreground: outlined ? theme.accent : (theme.colors.red || theme.accent)
        Material.roundedScale: outlined ? 8 : theme.radius
        Rectangle {
            visible: button.outlined
            anchors.centerIn: parent
            width: parent.width
            height: 36
            radius: 8
            color: Format.tint(theme.accent, button.down ? 0.16 : button.hovered ? 0.09 : 0.035)
            border.color: Format.tint(theme.accent, button.hovered || button.visualFocus ? 1 : 0.65)
        }
    }

    // Asks before something that can't simply be undone. Escape says no.
    Dialog {
        id: confirm
        objectName: "confirm"
        property string message
        property string acceptText
        property var action: null
        // A refresh while the dialog is open can change the branch or destination.
        property var pushTarget: null
        readonly property bool stalePush: pushTarget !== null && (backend.detached || backend.unborn
            || backend.currentPath !== pushTarget.path || backend.branch !== pushTarget.branch
            || backend.remote !== pushTarget.remote || backend.upstream !== pushTarget.upstream
            || backend.ahead !== pushTarget.ahead)
        onStalePushChanged: if (stalePush && visible) reject()
        anchors.centerIn: Overlay.overlay
        width: Math.min(460, win.width - 48)
        modal: true
        Overlay.modal: Rectangle { color: Format.scrim(theme) }
        focus: true
        Material.roundedScale: theme.radius
        background: PopupFrame {}
        // Every confirmation guards something hard to undo (a push, a discard,
        // a deleted stash), so a stray Space or Enter lands on Cancel.
        onOpened: cancelButton.forceActiveFocus()
        onAccepted: if (action && !stalePush) action()
        onClosed: {
            action = null
            pushTarget = null
        }

        Label {
            textFormat: Text.PlainText
            LayoutMirroring.enabled: win.rightToLeft
            width: confirm.availableWidth
            text: confirm.message
            wrapMode: Text.Wrap
            color: win.muted
        }
        footer: DialogButtonBox {
            LayoutMirroring.enabled: win.rightToLeft
            LayoutMirroring.childrenInherit: true
            horizontalPadding: confirm.pushTarget ? confirm.leftPadding : 8
            bottomPadding: confirm.pushTarget ? 12 : 0
            background: null
            Button {
                id: cancelButton
                objectName: "confirmCancel"
                text: qsTr("Cancel")
                flat: true
                DialogButtonBox.buttonRole: DialogButtonBox.RejectRole
                Material.roundedScale: theme.radius
            }
            DialogAction {
                objectName: "confirmAccept"
                text: confirm.acceptText
                enabled: !confirm.pushTarget || (win.canPush && !confirm.stalePush)
                outlined: confirm.pushTarget !== null
                DialogButtonBox.buttonRole: DialogButtonBox.AcceptRole
            }
        }
    }

    Dialog {
        id: pushError
        objectName: "pushError"
        property string details
        property string destination
        anchors.centerIn: Overlay.overlay
        width: Math.min(480, win.width - 48)
        modal: true
        Overlay.modal: Rectangle { color: Format.scrim(theme) }
        focus: true
        Material.roundedScale: theme.radius
        background: PopupFrame {}
        onOpened: dismissError.forceActiveFocus()
        onClosed: details = ""
        Connections {
            target: backend
            function onPushFailed(publishing, branch, remote, details) {
                pushError.title = publishing ? qsTr("Publish failed") : qsTr("Push failed")
                pushError.destination = branch + "  →  " + remote
                pushError.details = details || qsTr("Git exited without an error message.")
                pushError.open()
            }
        }
        ColumnLayout {
            width: pushError.availableWidth
            spacing: 12
            LayoutMirroring.enabled: win.rightToLeft
            LayoutMirroring.childrenInherit: true
            Label {
                textFormat: Text.PlainText
                Layout.fillWidth: true
                text: pushError.destination
                color: Format.fg(theme)
                font.weight: Font.DemiBold
                wrapMode: Text.Wrap
            }
            Label {
                textFormat: Text.PlainText
                Layout.fillWidth: true
                visible: text !== ""
                text: win.hint(pushError.details)
                color: win.muted
                wrapMode: Text.Wrap
            }
            ScrollView {
                Layout.fillWidth: true
                Layout.preferredHeight: Math.min(output.implicitHeight, win.height * 0.35)
                ScrollBar.horizontal.policy: ScrollBar.AlwaysOff
                clip: true
                background: Rectangle {
                    color: Format.inputBg(theme)
                    radius: 8
                    border.color: Format.inputBorder(theme)
                }
                Basic.TextArea {
                    id: output
                    objectName: "pushErrorOutput"
                    readOnly: true
                    selectByMouse: true
                    textFormat: TextEdit.PlainText
                    wrapMode: TextEdit.Wrap
                    text: pushError.details
                    font.family: "monospace"
                    font.pixelSize: Format.monoSize
                    padding: 12
                    color: Format.fg(theme)
                    background: null
                }
            }
        }
        footer: DialogButtonBox {
            LayoutMirroring.enabled: win.rightToLeft
            LayoutMirroring.childrenInherit: true
            horizontalPadding: pushError.leftPadding
            bottomPadding: 12
            background: null
            DialogAction {
                id: dismissError
                text: qsTr("Dismiss")
                DialogButtonBox.buttonRole: DialogButtonBox.RejectRole
            }
        }
    }

    Popup {
        id: help
        objectName: "help"
        anchors.centerIn: Overlay.overlay
        modal: true
        Overlay.modal: Rectangle { color: Format.scrim(theme) }
        focus: true
        padding: win.height < 650 ? 16 : 24
        background: PopupFrame {}

        ColumnLayout {
            spacing: Math.min(8, Math.max(1, Math.floor((win.height - 506) / 18)))
            LayoutMirroring.enabled: win.rightToLeft
            LayoutMirroring.childrenInherit: true

            Repeater {
                model: [
                    { keys: "Ctrl+T", action: qsTr("Choose a repository") },
                    { keys: "Ctrl+B", action: qsTr("Choose a branch") },
                    { keys: "Ctrl+E", action: qsTr("Choose a worktree") },
                    { keys: "Ctrl+Shift+N", action: qsTr("New branch") },
                    { keys: "Ctrl+1 / Ctrl+2", action: qsTr("Changes / History") },
                    { keys: "Ctrl+F", action: qsTr("Search commits") },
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
                    { keys: "Ctrl+,", action: qsTr("Settings") },
                    { keys: "F1", action: qsTr("Show or hide the shortcuts") },
                    { keys: "Ctrl+Q", action: qsTr("Quit") }
                ]
                delegate: RowLayout {
                    required property var modelData
                    spacing: 18

                    Item {
                        Layout.preferredWidth: 148
                        implicitHeight: keyBadge.implicitHeight
                        Rectangle {
                            id: keyBadge
                            implicitWidth: keyLabel.implicitWidth + 14
                            implicitHeight: 24
                            radius: Math.min(4, theme.radius)
                            color: Format.panel(theme)
                            border.width: 1
                            border.color: Format.inputBorder(theme)
                            Label {
                                id: keyLabel
                                textFormat: Text.PlainText
                                anchors.centerIn: parent
                                text: modelData.keys
                                color: theme.accent
                                font.family: "monospace"
                                font.pixelSize: 12
                                font.bold: true
                            }
                        }
                    }
                    Label {
                        textFormat: Text.PlainText
                        text: modelData.action
                        font.pixelSize: 14
                        color: Format.fg(theme)
                    }
                }
            }
        }
    }
}
