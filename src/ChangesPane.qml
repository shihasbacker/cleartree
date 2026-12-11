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
            Layout.preferredHeight: 35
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
                    Layout.fillWidth: true
                    text: qsTr("%Ln changed files", "", backend.changes.length)
                    color: root.muted
                    font.pixelSize: 12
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
                    Layout.fillWidth: true
                    Layout.preferredHeight: 34
                    RowLayout {
                        anchors.fill: parent
                        anchors.leftMargin: 14
                        anchors.rightMargin: 12
                        spacing: 8
                        Label {
                            text: "\uf187"
                            font.family: "JetBrainsMono Nerd Font"
                            color: root.muted
                        }
                        Label {
                            Layout.fillWidth: true
                            text: qsTr("Stashed changes")
                            font.pixelSize: 13
                            font.bold: true
                            elide: Text.ElideRight
                        }
                        Pill {
                            text: backend.stashes.length
                            tone: root.muted
                        }
                        Label {
                            text: stashSection.expanded ? "▾" : "▸"
                            color: root.muted
                        }
                    }
                    MouseArea {
                        anchors.fill: parent
                        cursorShape: Qt.PointingHandCursor
                        onClicked: stashSection.expanded = !stashSection.expanded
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
                                Layout.fillWidth: true
                                text: stashRow.modelData.message || qsTr("Stashed changes")
                                font.pixelSize: 13
                                font.bold: stashRow.selected
                                elide: Text.ElideRight
                            }
                            Label {
                                Layout.fillWidth: true
                                text: qsTr("%1 · %2").arg(stashRow.modelData.branch)
                                                     .arg(Format.relative(stashRow.modelData.time, root.now, translator.language))
                                font.pixelSize: 11
                                color: root.muted
                                elide: Text.ElideRight
                            }
                            Item { Layout.fillHeight: true }
                        }
                    }
                }
            }
        }

        // The commit box.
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
                spacing: 8

                InputField {
                    id: summary
                    objectName: "summary"
                    Layout.fillWidth: true
                    placeholderText: qsTr("Summary (required)")
                    onAccepted: root.commit()
                }
                Basic.TextArea {
                    id: description
                    objectName: "description"
                    Layout.fillWidth: true
                    Layout.preferredHeight: 82
                    placeholderText: qsTr("Description")
                    wrapMode: TextEdit.Wrap
                    font.pixelSize: 13
                    padding: 10
                    color: Format.fg(theme)
                    placeholderTextColor: Format.subtle(theme)
                    selectionColor: theme.accent
                    selectedTextColor: theme.accentForeground
                    background: Rectangle {
                        radius: Math.min(6, theme.radius)
                        color: Format.inputBg(theme)
                        border.width: description.activeFocus ? 1.5 : 1
                        border.color: description.activeFocus ? theme.accent : Format.inputBorder(theme)
                        Behavior on border.color { ColorAnimation { duration: 110 } }
                    }
                }
                Button {
                    id: commitButton
                    objectName: "commitButton"
                    Layout.fillWidth: true
                    Layout.preferredHeight: 36
                    Layout.topMargin: 2
                    highlighted: true
                    enabled: root.canCommit
                    focusPolicy: Qt.NoFocus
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
                        color: !commitButton.enabled ? "transparent"
                             : commitButton.down ? Qt.darker(theme.accent, 1.12)
                             : commitButton.hovered ? Qt.lighter(theme.accent, 1.08)
                             : theme.accent
                        border.width: commitButton.enabled ? 0 : 1
                        border.color: Format.border(theme)
                        Behavior on color { ColorAnimation { duration: 100 } }
                    }
                    contentItem: Label {
                        text: commitButton.text
                        font.pixelSize: 13
                        font.bold: true
                        color: commitButton.enabled ? theme.accentForeground : Format.subtle(theme)
                        horizontalAlignment: Text.AlignHCenter
                        verticalAlignment: Text.AlignVCenter
                        elide: Text.ElideMiddle
                    }
                }
            }
        }
    }

    // Everything at once.
    Menu {
        id: allMenu
        objectName: "changesMenu"
        Material.roundedScale: theme.radius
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
        Material.roundedScale: theme.radius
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
        Material.roundedScale: theme.radius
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
