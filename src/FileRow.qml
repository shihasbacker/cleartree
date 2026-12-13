import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import "Format.js" as Format

// One changed file in a list: an optional tick, the folder dimmed and the
// file's own name in full, and how it changed.
Item {
    id: root
    property string path
    property string status: "M"
    property bool selected: false
    // -1 hides the tick; otherwise 0 (off) or 1 (on).
    property int tick: -1
    signal clicked()
    signal doubleClicked()
    signal toggled()
    // A right-click, for the row's menu.
    signal contextRequested()

    readonly property int slash: path.lastIndexOf("/")
    readonly property bool compact: ListView.view && ListView.view.height < 240
    implicitHeight: compact ? 36 : slash >= 0 ? 52 : 40

    ToolTip {
        id: fileTip
        readonly property bool showPath: filename.truncated || folder.truncated
        visible: area.containsMouse && (showPath || (root.tick >= 0 && root.status !== "D"))
        delay: 450
        width: Math.min(implicitWidth, 420)
        contentItem: Label {
            textFormat: Text.PlainText
            text: fileTip.showPath ? root.path : qsTr("Double-click to open in editor")
            color: theme.background
            wrapMode: Text.WrapAnywhere
        }
        background: Rectangle {
            color: theme.foreground
            radius: 6
        }
    }

    Rectangle {
        anchors.fill: parent
        anchors.leftMargin: 6
        anchors.rightMargin: 6
        anchors.topMargin: 1
        anchors.bottomMargin: 1
        radius: 8
        color: root.selected ? Format.selected(theme)
             : area.containsMouse ? Format.hover(theme) : "transparent"
    }
    MouseArea {
        id: area
        anchors.fill: parent
        hoverEnabled: true
        acceptedButtons: Qt.LeftButton | Qt.RightButton
        onDoubleClicked: mouse => { if (mouse.button === Qt.LeftButton) root.doubleClicked() }
        onClicked: mouse => mouse.button === Qt.RightButton ? root.contextRequested() : root.clicked()
    }
    RowLayout {
        anchors.fill: parent
        anchors.leftMargin: 14
        anchors.rightMargin: 14
        spacing: 10

        TickBox {
            visible: root.tick >= 0
            tick: Math.max(0, root.tick)
            onToggled: root.toggled()
        }
        UiIcon {
            visible: !root.compact && root.width >= 225
            readonly property string fileName: Format.base(root.path)
            // Only a dot after the first character starts an extension, so
            // "Makefile" and ".gitignore" stay documents.
            readonly property string extension: fileName.lastIndexOf(".") > 0
                                                ? fileName.substring(fileName.lastIndexOf(".") + 1).toLowerCase() : ""
            name: {
                switch (extension) {
                case "json": case "toml": case "yaml": case "yml": return "braces"
                case "jpg": case "jpeg": case "png": case "svg": case "webp": return "image"
                case "js": case "ts": case "jsx": case "tsx": case "qml": case "py":
                case "c": case "cpp": case "h": case "rs": case "go": case "html":
                case "css": case "rb": case "java": return "editor"
                default: return "document"
                }
            }
            size: 17
            color: name === "braces" ? theme.colors.yellow : name === "image" ? theme.colors.green
                 : name === "editor" ? theme.colors.blue : Format.muted(theme)
        }
        Column {
            Layout.fillWidth: true
            spacing: 1
            FilePath {
                id: filename
                width: parent.width
                path: root.compact ? root.path : root.path.substring(root.slash + 1)
                emphasized: root.selected
            }
            Label {
                id: folder
                textFormat: Text.PlainText
                width: parent.width
                visible: !root.compact && root.slash >= 0
                text: root.path.substring(0, root.slash)
                // Paths read left to right, like the file name above.
                LayoutMirroring.enabled: false
                horizontalAlignment: Text.AlignLeft
                font.pixelSize: 12
                color: Format.muted(theme)
                elide: Text.ElideLeft
            }
        }
        StatusBadge { status: root.status }
    }
}
