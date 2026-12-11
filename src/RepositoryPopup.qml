import QtQuick
import QtQuick.Controls
import QtQuick.Controls.Material
import QtQuick.Layouts
import "Format.js" as Format

// The repository list: filter as you type, grouped by GitHub owner, and
// what needs attention on the right.
// Repositories that aren't on GitHub show only once added (pinned); "Show
// all" lists them so they can be.
Popup {
    id: root
    padding: 0
    topPadding: 0
    focus: true
    // The main repository of what is open, so it is marked even while one
    // of its worktrees is open.
    property string mainPath
    readonly property color muted: Format.muted(theme)
    readonly property bool rightToLeft: Qt.application.layoutDirection === Qt.RightToLeft

    // The filtered list, with a heading row before each group: a GitHub
    // owner, the added repositories, or the rest. Worktrees aren't listed:
    // the toolbar's worktree button picks among the open repository's.
    readonly property var rows: {
        const needle = filter.text.trim().toLowerCase()
        const result = []
        let group = null
        for (const repository of backend.repositories) {
            if (repository.worktree)
                continue
            const haystack = [repository.group, repository.folder, repository.name, repository.branch].join(" ").toLowerCase()
            if (needle !== "" && haystack.indexOf(needle) < 0)
                continue
            const key = repository.github ? repository.group : repository.pinned ? ":added" : ":other"
            if (key !== group) {
                group = key
                result.push({ header: true, group: key })
            }
            result.push(repository)
        }
        return result
    }
    property int highlighted: -1

    function firstRepository(from, step) {
        for (let i = from; i >= 0 && i < rows.length; i += step)
            if (!rows[i].header)
                return i
        return -1
    }
    function move(step) {
        const next = firstRepository(highlighted + step, step)
        if (next >= 0) {
            highlighted = next
            list.positionViewAtIndex(next, ListView.Contain)
        }
    }
    function choose(index) {
        if (index >= 0 && index < rows.length && !rows[index].header) {
            backend.openRepository(rows[index].path)
            close()
        }
    }

    onOpened: {
        filter.text = ""
        highlighted = -1
        for (let i = 0; i < rows.length; ++i)
            if (rows[i].path === root.mainPath || rows[i].path === backend.currentPath)
                highlighted = i
        if (highlighted >= 0)
            list.positionViewAtIndex(highlighted, ListView.Center)
        filter.forceActiveFocus()
    }
    onRowsChanged: if (highlighted < 0 || highlighted >= rows.length || rows[highlighted].header)
                       highlighted = firstRepository(0, 1)

    background: PopupFrame {}

    ColumnLayout {
        anchors.fill: parent
        anchors.margins: 10
        spacing: 8
        LayoutMirroring.enabled: root.rightToLeft
        LayoutMirroring.childrenInherit: true

        InputField {
            id: filter
            objectName: "repositoryFilter"
            Layout.fillWidth: true
            glyph: ""
            placeholderText: qsTr("Filter repositories")
            Keys.onDownPressed: root.move(1)
            Keys.onUpPressed: root.move(-1)
            onAccepted: root.choose(root.highlighted)
        }

        ListView {
            id: list
            objectName: "repositoryList"
            Layout.fillWidth: true
            Layout.fillHeight: true
            clip: true
            model: root.rows
            boundsBehavior: Flickable.StopAtBounds
            ScrollBar.vertical: ScrollBar {}

            delegate: Rectangle {
                id: row
                required property var modelData
                required property int index
                readonly property bool header: modelData.header === true
                readonly property bool open: modelData.path === backend.currentPath
                readonly property bool family: modelData.path === root.mainPath
                width: ListView.view.width
                height: header ? (index === 0 ? 24 : 34) : 34
                radius: Math.min(5, theme.radius)
                color: !header && index === root.highlighted ? Format.selected(theme) : "transparent"

                RowLayout {
                    visible: row.header
                    anchors.fill: parent
                    anchors.leftMargin: 8
                    anchors.bottomMargin: 5
                    spacing: 6
                    Label {
                        textFormat: Text.PlainText
                        Layout.alignment: Qt.AlignBottom
                        visible: !String(row.modelData.group).startsWith(":")
                        text: "\uf09b"
                        font.family: "JetBrainsMono Nerd Font"
                        font.pixelSize: 12
                        color: root.muted
                    }
                    Label {
                        textFormat: Text.PlainText
                        Layout.fillWidth: true
                        Layout.alignment: Qt.AlignBottom
                        text: row.modelData.group === ":added" ? qsTr("Added").toUpperCase()
                            : row.modelData.group === ":other" ? qsTr("Not on GitHub").toUpperCase()
                            : String(row.modelData.group || "").toUpperCase()
                        font.pixelSize: 10
                        font.bold: true
                        font.letterSpacing: 0.6
                        color: root.muted
                        elide: Text.ElideRight
                    }
                }
                Rectangle {
                    visible: !row.header && (row.open || row.family)
                    x: 0
                    width: 3
                    height: parent.height - 12
                    anchors.verticalCenter: parent.verticalCenter
                    radius: 1.5
                    color: theme.accent
                }

                MouseArea {
                    anchors.fill: parent
                    enabled: !row.header
                    hoverEnabled: true
                    onEntered: root.highlighted = row.index
                    onClicked: root.choose(row.index)
                }
                RowLayout {
                    visible: !row.header
                    anchors.fill: parent
                    anchors.leftMargin: 12
                    anchors.rightMargin: 10
                    spacing: 8

                    Label {
                        textFormat: Text.PlainText
                        text: "\uf401"
                        font.family: "JetBrainsMono Nerd Font"
                        color: row.open || row.family ? theme.accent : root.muted
                    }
                    Label {
                        textFormat: Text.PlainText
                        Layout.fillWidth: true
                        text: row.modelData.name || ""
                        font.bold: row.open || row.family
                        font.pixelSize: 13
                        color: row.open || row.family || row.index === root.highlighted ? Format.fg(theme) : theme.foreground
                        elide: Text.ElideRight
                    }
                    Pill {
                        visible: (row.modelData.behind || 0) > 0
                        text: "↓" + row.modelData.behind
                        tone: theme.colors.blue || theme.accent
                    }
                    Pill {
                        visible: (row.modelData.ahead || 0) > 0
                        text: "↑" + row.modelData.ahead
                        tone: theme.colors.green || theme.accent
                    }
                    Rectangle {
                        visible: (row.modelData.changes || 0) > 0
                        implicitWidth: 8
                        implicitHeight: 8
                        radius: 4
                        color: theme.colors.yellow || theme.accent
                        ToolTip.visible: changesHover.hovered
                        ToolTip.text: qsTr("%Ln uncommitted changes", "", row.modelData.changes || 0)
                        HoverHandler { id: changesHover }
                    }
                    // Keeps a repository that isn't on GitHub in the list.
                    Label {
                        textFormat: Text.PlainText
                        objectName: "pin"
                        visible: !row.modelData.github
                        text: "\uf435"
                        font.family: "JetBrainsMono Nerd Font"
                        color: row.modelData.pinned ? theme.accent : root.muted
                        opacity: row.modelData.pinned || pinArea.containsMouse ? 1 : 0.55
                        ToolTip.visible: pinArea.containsMouse
                        ToolTip.text: row.modelData.pinned ? qsTr("Remove from the list") : qsTr("Keep in the list")
                        MouseArea {
                            id: pinArea
                            anchors.fill: parent
                            anchors.margins: -6
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: backend.setPinned(row.modelData.path, !row.modelData.pinned)
                        }
                    }
                }
            }

            Label {
                textFormat: Text.PlainText
                anchors.centerIn: parent
                width: parent.width - 32
                horizontalAlignment: Text.AlignHCenter
                wrapMode: Text.Wrap
                visible: list.count === 0
                text: backend.scanning ? qsTr("Looking for repositories…")
                    : backend.repositories.length === 0 && backend.hiddenCount > 0 ? qsTr("None of these repositories is on GitHub. Show more to add some.")
                    : backend.repositories.length === 0 ? qsTr("No git repositories under %1").arg(backend.roots.join(", "))
                    : qsTr("No repository matches")
                color: root.muted
            }
        }

        Rectangle {
            Layout.fillWidth: true
            Layout.preferredHeight: 1
            color: Format.border(theme)
        }
        RowLayout {
            Layout.fillWidth: true
            spacing: 8
            Label {
                textFormat: Text.PlainText
                Layout.fillWidth: true
                leftPadding: 4
                text: backend.scanning ? qsTr("Looking for repositories…")
                    : qsTr("%Ln repositories", "", backend.repositories.filter(r => !r.worktree).length)
                color: root.muted
                font.pixelSize: 11
                elide: Text.ElideRight
                ToolTip.visible: footerHover.hovered
                ToolTip.text: qsTr("Found in %1").arg(backend.roots.join(", "))
                HoverHandler { id: footerHover }
            }
            Button {
                objectName: "showAll"
                flat: true
                visible: backend.showAll || backend.hiddenCount > 0
                text: backend.showAll ? qsTr("Show fewer") : qsTr("Show %Ln more", "", backend.hiddenCount)
                focusPolicy: Qt.NoFocus
                font.pixelSize: 12
                Material.roundedScale: theme.radius
                onClicked: backend.showAll = !backend.showAll
            }
            Button {
                flat: true
                enabled: !backend.scanning
                text: qsTr("Look again")
                focusPolicy: Qt.NoFocus
                font.pixelSize: 12
                Material.roundedScale: theme.radius
                onClicked: backend.rescan()
            }
        }
    }
}
