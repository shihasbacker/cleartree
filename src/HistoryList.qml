import QtQuick
import QtQuick.Controls
import QtQuick.Controls.Material
import QtQuick.Layouts
import "Format.js" as Format

// The left side of the History tab: the branch's commits, newest first,
// with their tags and the ones the remote doesn't have yet marked.
Item {
    id: root
    property alias list: commits
    property double now: Date.now()
    readonly property color muted: Format.muted(theme)

    function focusSearch() {
        search.forceActiveFocus()
        search.selectAll()
    }
    function move(step) {
        if (commits.count === 0)
            return
        backend.selectCommit(Math.max(0, Math.min(commits.count - 1, backend.selectedCommit + step)))
        if (backend.selectedCommit >= 0)
            commits.positionViewAtIndex(backend.selectedCommit, ListView.Contain)
    }
    InputField {
        id: search
        objectName: "historySearch"
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.top: parent.top
        anchors.margins: 10
        iconName: "search"
        placeholderText: qsTr("Search commits")
        Accessible.name: placeholderText
        rightPadding: clearSearch.visible ? 36 : 10
        onTextChanged: {
            if (text === "") {
                debounce.stop()
                backend.historyQuery = ""
            } else {
                debounce.restart()
            }
        }
        Keys.onDownPressed: root.move(1)
        Keys.onUpPressed: root.move(-1)
        Keys.onEscapePressed: {
            if (text !== "")
                clear()
            else
                commits.forceActiveFocus()
        }
        onAccepted: commits.forceActiveFocus()
        IconButton {
            id: clearSearch
            objectName: "clearHistorySearch"
            anchors.right: parent.right
            anchors.rightMargin: 4
            anchors.verticalCenter: parent.verticalCenter
            visible: search.text !== ""
            iconName: "close"
            text: qsTr("Clear search")
            onClicked: {
                search.clear()
                search.forceActiveFocus()
            }
        }
        Timer {
            id: debounce
            interval: 180
            onTriggered: backend.historyQuery = search.text
        }
    }
    Connections {
        target: backend
        function onCurrentChanged() { search.clear() }
    }
    Label {
        id: results
        objectName: "historyResults"
        textFormat: Text.PlainText
        anchors.top: search.bottom
        anchors.left: search.left
        anchors.leftMargin: 4
        visible: search.text.trim() !== ""
        height: visible ? 26 : 0
        verticalAlignment: Text.AlignVCenter
        text: debounce.running || backend.searching ? qsTr("Searching…")
            : commits.count === 500 ? qsTr("Showing the latest 500 matches")
            : qsTr("%Ln matching commits", "", commits.count)
        font.pixelSize: 12
        color: root.muted
    }

    ListView {
        id: commits
        objectName: "historyList"
        anchors.top: results.bottom
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.bottom: parent.bottom
        anchors.topMargin: 6
        clip: true
        model: backend.commits
        currentIndex: backend.selectedCommit
        boundsBehavior: Flickable.StopAtBounds
        ScrollBar.vertical: ScrollBar {}

        delegate: Rectangle {
            id: row
            required property var modelData
            required property int index
            readonly property bool selected: index === backend.selectedCommit
            readonly property var tags: String(modelData.refs).split(", ")
                                            .filter(ref => ref.startsWith("tag: "))
                                            .map(ref => ref.substring(5))
            width: ListView.view.width
            height: 62
            color: selected ? Format.selected(theme)
                 : area.containsMouse ? Format.hover(theme)
                 : "transparent"

            Rectangle {
                visible: row.selected
                width: 3
                height: parent.height
                color: theme.accent
            }
            MouseArea {
                id: area
                anchors.fill: parent
                hoverEnabled: true
                onClicked: backend.selectCommit(row.index)
            }
            Rectangle {
                anchors.bottom: parent.bottom
                anchors.left: parent.left
                anchors.right: parent.right
                height: 1
                color: Format.borderSubtle(theme)
            }
            ColumnLayout {
                anchors.fill: parent
                anchors.leftMargin: 14
                anchors.rightMargin: 12
                anchors.topMargin: 8
                anchors.bottomMargin: 8
                spacing: 4

                RowLayout {
                    Layout.fillWidth: true
                    spacing: 6
                    Label {
                        textFormat: Text.PlainText
                        Layout.fillWidth: true
                        text: row.modelData.summary
                        elide: Text.ElideRight
                        font.pixelSize: Format.bodySize
                        font.weight: row.selected ? Font.DemiBold : Font.Medium
                        color: row.selected ? Format.fg(theme) : theme.foreground
                    }
                    Pill {
                        visible: row.modelData.unpushed
                        text: "↑"
                        ToolTip.visible: unpushedHover.hovered
                        ToolTip.text: qsTr("Not pushed yet")
                        HoverHandler { id: unpushedHover }
                    }
                }
                RowLayout {
                    Layout.fillWidth: true
                    spacing: 6
                    Avatar {
                        implicitWidth: 16
                        implicitHeight: 16
                        name: row.modelData.author
                    }
                    Label {
                        textFormat: Text.PlainText
                        Layout.fillWidth: true
                        text: qsTr("%1 · %2").arg(row.modelData.author)
                                             .arg(Format.relative(row.modelData.time, root.now, translator.language))
                        elide: Text.ElideRight
                        font.pixelSize: 12
                        color: root.muted
                    }
                    Repeater {
                        model: row.tags.slice(0, 2)
                        Pill {
                            required property string modelData
                            text: modelData
                            Layout.maximumWidth: row.width / 4
                            tone: theme.colors.magenta || theme.accent
                        }
                    }
                }
            }
        }

        Label {
            textFormat: Text.PlainText
            anchors.centerIn: parent
            width: parent.width - 48
            horizontalAlignment: Text.AlignHCenter
            wrapMode: Text.Wrap
            visible: commits.count === 0
            text: backend.unborn ? qsTr("No commits yet")
                : backend.historyQuery !== "" && !backend.searching ? qsTr("No matching commits") : ""
            color: root.muted
        }
    }
}
