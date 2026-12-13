import QtQuick
import QtQuick.Controls
import "Format.js" as Format

// Give the filename first claim on space as the pane narrows. Keep the
// extension visible even when the filename itself has to shrink.
Item {
    id: root
    required property string path
    property bool emphasized: false
    property bool monospace: false
    readonly property int slash: path.lastIndexOf("/")
    readonly property bool truncated: name.truncated || folder.truncated || (slash >= 0 && !folder.visible)
    implicitHeight: name.implicitHeight
    LayoutMirroring.enabled: false
    LayoutMirroring.childrenInherit: true
    clip: true

    TextMetrics {
        id: folderSize
        text: folder.text
        font: folder.font
    }
    TextMetrics {
        id: nameSize
        text: name.text
        font: name.font
    }
    Label {
        id: folder
        textFormat: Text.PlainText
        anchors.left: parent.left
        anchors.verticalCenter: parent.verticalCenter
        readonly property real available: root.width - Math.ceil(nameSize.advanceWidth)
        visible: width > 0
        width: available > 12 ? Math.min(Math.ceil(folderSize.advanceWidth), available) : 0
        text: root.path.substring(0, root.slash + 1)
        color: Format.muted(theme)
        font.family: name.font.family
        font.pixelSize: name.font.pixelSize
        elide: Text.ElideLeft
    }
    Label {
        id: name
        textFormat: Text.PlainText
        anchors.left: folder.right
        anchors.right: parent.right
        anchors.verticalCenter: parent.verticalCenter
        text: root.path.substring(root.slash + 1)
        color: root.emphasized ? Format.fg(theme) : theme.foreground
        font.family: root.monospace ? "monospace" : Format.uiFamily
        font.pixelSize: root.monospace ? Format.monoSize : Format.bodySize
        font.weight: root.emphasized ? Font.DemiBold : Font.Normal
        elide: Text.ElideMiddle
    }
}
