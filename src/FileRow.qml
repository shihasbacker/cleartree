import QtQuick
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

    implicitHeight: 36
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
        FilePath {
            Layout.fillWidth: true
            path: root.path
            emphasized: root.selected
        }
        StatusBadge { status: root.status }
    }
}
