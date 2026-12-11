import QtQuick
import QtQuick.Controls
import QtQuick.Layouts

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
    readonly property color muted: theme.colors.dark_foreground || theme.foreground

    implicitHeight: 32
    color: selected ? (theme.colors.selection || theme.background)
         : area.containsMouse ? Qt.rgba(theme.foreground.r, theme.foreground.g, theme.foreground.b, 0.04)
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
        // A path reads left to right in every language.
        RowLayout {
            Layout.fillWidth: true
            spacing: 0
            LayoutMirroring.enabled: false
            LayoutMirroring.childrenInherit: true
            Label {
                Layout.fillWidth: true
                Layout.minimumWidth: 0
                Layout.maximumWidth: implicitWidth
                visible: root.slash >= 0
                text: root.path.substring(0, root.slash + 1)
                color: root.muted
                elide: Text.ElideLeft
                // Shortened, the folder still meets the file's name.
                horizontalAlignment: Text.AlignRight
                font.pixelSize: 13
            }
            Label {
                Layout.maximumWidth: root.width - 90
                text: root.path.substring(root.slash + 1)
                elide: Text.ElideRight
                font.pixelSize: 13
            }
            Item { Layout.fillWidth: true }
        }
        StatusBadge { status: root.status }
    }
}
