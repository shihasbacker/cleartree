import QtQuick
import QtQuick.Controls
import QtQuick.Controls.Material
import QtQuick.Layouts
import "Format.js" as Format

// The branch list: filter as you type, local branches first. A branch that
// is checked out in another worktree opens that worktree instead.
Popup {
    id: root
    padding: 0
    focus: true
    signal newBranchRequested()
    readonly property color muted: Format.muted(theme)
    readonly property bool rightToLeft: Qt.application.layoutDirection === Qt.RightToLeft

    readonly property var rows: {
        let needle = filter.text.trim().toLowerCase()
        let result = []
        let section = ""
        let branches = backend.branches
        for (let i = 0; i < branches.length; ++i) {
            let branch = branches[i]
            if (needle !== "" && branch.name.toLowerCase().indexOf(needle) < 0)
                continue
            let kind = branch.remote ? "remote" : "local"
            if (kind !== section) {
                section = kind
                result.push({ header: true, kind: kind })
            }
            result.push(branch)
        }
        return result
    }
    property int highlighted: -1

    function firstBranch(from, step) {
        for (let i = from; i >= 0 && i < rows.length; i += step)
            if (!rows[i].header)
                return i
        return -1
    }
    function move(step) {
        let next = firstBranch(highlighted + step, step)
        if (next >= 0) {
            highlighted = next
            list.positionViewAtIndex(next, ListView.Contain)
        }
    }
    function choose(index) {
        if (index < 0 || index >= rows.length || rows[index].header)
            return
        let branch = rows[index]
        if (branch.worktree !== "")
            backend.openRepository(branch.worktree)
        else if (!branch.current)
            backend.switchBranch(branch.name, branch.remote)
        close()
    }

    // It opens on the branch you're on, so Up and Down start from there.
    onOpened: {
        filter.text = ""
        highlighted = firstBranch(0, 1)
        for (let i = 0; i < rows.length; ++i)
            if (rows[i].current)
                highlighted = i
        list.positionViewAtIndex(highlighted, ListView.Contain)
        filter.forceActiveFocus()
    }
    onRowsChanged: if (highlighted >= rows.length || highlighted < 0 || rows[highlighted].header)
                       highlighted = firstBranch(0, 1)

    background: PopupFrame { backdrop: root.parent }

    ColumnLayout {
        anchors.fill: parent
        anchors.margins: 10
        spacing: 8
        LayoutMirroring.enabled: root.rightToLeft
        LayoutMirroring.childrenInherit: true

        RowLayout {
            Layout.fillWidth: true
            spacing: 8
            InputField {
                id: filter
                objectName: "branchFilter"
                Layout.fillWidth: true
                iconName: "search"
                placeholderText: qsTr("Filter branches")
                Keys.onDownPressed: root.move(1)
                Keys.onUpPressed: root.move(-1)
                onAccepted: root.choose(root.highlighted)
            }
            Button {
                text: qsTr("New branch")
                focusPolicy: Qt.NoFocus
                flat: true
                font.pixelSize: 14
                Material.roundedScale: theme.radius
                onClicked: {
                    root.close()
                    root.newBranchRequested()
                }
            }
        }

        ListView {
            id: list
            objectName: "branchList"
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
                width: ListView.view.width
                height: modelData.header ? 30 : 34
                radius: 5
                color: !modelData.header && index === root.highlighted ? Format.selected(theme) : "transparent"

                Label {
                    textFormat: Text.PlainText
                    visible: row.modelData.header === true
                    anchors.fill: parent
                    anchors.leftMargin: 6
                    verticalAlignment: Text.AlignBottom
                    bottomPadding: 4
                    text: (row.modelData.kind === "remote" ? qsTr("Remote branches") : qsTr("Local branches")).toUpperCase()
                    font.pixelSize: 11
                    font.bold: true
                    font.letterSpacing: 0.6
                    color: root.muted
                }
                RowLayout {
                    visible: row.modelData.header !== true
                    anchors.fill: parent
                    anchors.leftMargin: 10
                    anchors.rightMargin: copyBranch.visible ? 36 : 10
                    spacing: 8
                    Label {
                        textFormat: Text.PlainText
                        Layout.preferredWidth: 14
                        text: row.modelData.current ? "✓" : ""
                        color: theme.accent
                        font.bold: true
                    }
                    Label {
                        textFormat: Text.PlainText
                        Layout.fillWidth: true
                        text: row.modelData.name || ""
                        font.weight: row.modelData.current ? Font.DemiBold : Font.Normal
                        font.pixelSize: 14
                        color: row.modelData.current === true || row.index === root.highlighted ? Format.fg(theme) : theme.foreground
                        elide: Text.ElideRight
                    }
                    Pill {
                        visible: (row.modelData.worktree || "") !== ""
                        Layout.maximumWidth: 150
                        text: qsTr("in worktree %1").arg(String(row.modelData.worktree || "").split("/").pop())
                        tone: root.muted
                    }
                }
                IconButton {
                    id: copyBranch
                    objectName: "copyBranch"
                    z: 1
                    anchors.right: parent.right
                    anchors.rightMargin: 4
                    anchors.verticalCenter: parent.verticalCenter
                    visible: !row.modelData.header && row.index === root.highlighted
                    text: qsTr("Copy branch name")
                    iconName: "copy"
                    onClicked: backend.copyText(row.modelData.name)
                }
                MouseArea {
                    anchors.fill: parent
                    enabled: row.modelData.header !== true
                    hoverEnabled: true
                    onEntered: root.highlighted = row.index
                    onClicked: root.choose(row.index)
                }
            }

            Label {
                textFormat: Text.PlainText
                anchors.centerIn: parent
                visible: list.count === 0
                text: qsTr("No branch matches")
                color: root.muted
            }
        }
    }
}
