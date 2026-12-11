import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import "Format.js" as Format

// One changed file in a list: an optional tick, the folder dimmed and the
// file's own name in full, and how it changed.
Rectangle {
    id: root
    property string path
    property string status: "M"
    property bool selected: false
    // -1 hides the tick; otherwise 0 (off) or 1 (on).
    property int tick: -1
    signal clicked()
    signal toggled()
    // A right-click, for the row's menu.
    signal contextRequested()

    readonly property int slash: path.lastIndexOf("/")
    readonly property string dirText: slash >= 0 ? path.substring(0, slash + 1) : ""
    readonly property string fileText: path.substring(slash + 1)
    readonly property color muted: Format.muted(theme)

    implicitHeight: 31
    color: selected ? Format.selected(theme)
         : area.containsMouse ? Format.hover(theme)
         : "transparent"

    Rectangle {
        visible: root.selected
        width: 3
        height: parent.height
        color: theme.accent
    }
    MouseArea {
        id: area
        anchors.fill: parent
        hoverEnabled: true
        acceptedButtons: Qt.LeftButton | Qt.RightButton
        onClicked: mouse => mouse.button === Qt.RightButton ? root.contextRequested() : root.clicked()
    }
    RowLayout {
        anchors.fill: parent
        anchors.leftMargin: 14
        anchors.rightMargin: 12
        spacing: 10

        TickBox {
            visible: root.tick >= 0
            tick: Math.max(0, root.tick)
            onToggled: root.toggled()
        }
        // A path reads left to right in every language. Measure both halves
        // upfront so the folder stays full-width while there is room and
        // elides cleanly from the left only when the path exceeds the row.
        Item {
            id: pathArea
            Layout.fillWidth: true
            implicitHeight: nameLabel.implicitHeight
            LayoutMirroring.enabled: false
            LayoutMirroring.childrenInherit: true
            clip: true

            TextMetrics {
                id: dirMeasure
                font: dirLabel.font
                text: root.dirText
            }
            TextMetrics {
                id: nameMeasure
                font: nameLabel.font
                text: root.fileText
            }

            readonly property real nameShare: Math.min(nameMeasure.advanceWidth + 2, pathArea.width)
            readonly property real dirMax: Math.max(0, pathArea.width - nameShare)
            readonly property real dirWidth: root.dirText !== "" && dirMax > 12
                                             ? Math.min(dirMeasure.advanceWidth + 1, dirMax)
                                             : 0

            Label {
                id: dirLabel
                textFormat: Text.PlainText
                anchors.left: parent.left
                anchors.verticalCenter: parent.verticalCenter
                visible: pathArea.dirWidth > 0
                width: pathArea.dirWidth
                text: root.dirText
                color: root.muted
                elide: Text.ElideLeft
                font.pixelSize: 13
            }
            Label {
                id: nameLabel
                textFormat: Text.PlainText
                anchors.left: dirLabel.visible ? dirLabel.right : parent.left
                anchors.verticalCenter: parent.verticalCenter
                width: Math.max(0, pathArea.width - pathArea.dirWidth)
                text: root.fileText
                color: root.selected ? Format.fg(theme) : theme.foreground
                font.pixelSize: 13
                font.weight: root.selected ? Font.DemiBold : Font.Normal
                elide: Text.ElideRight
            }
        }
        StatusBadge { status: root.status }
    }
}
