import QtQuick
import QtQuick.Controls
import "Format.js" as Format

// Keep Git's status letters visible, with a full description on hover.
Rectangle {
    id: root
    property string status: "M"
    readonly property color tone: status === "A" ? (theme.colors.green || "#9ece6a")
                                : status === "D" ? (theme.colors.red || "#f7768e")
                                : status === "R" ? (theme.colors.blue || "#7aa2f7")
                                : status === "U" ? (theme.colors.magenta || "#ad8ee6")
                                : (theme.colors.yellow || "#e0af68")
    readonly property string description: status === "A" ? qsTr("Added")
                                         : status === "D" ? qsTr("Deleted")
                                         : status === "R" ? qsTr("Renamed")
                                         : status === "U" ? qsTr("Conflict")
                                         : qsTr("Modified")
    implicitWidth: 20
    implicitHeight: 20
    radius: 6
    color: Format.tint(tone, theme.light ? 0.13 : 0.14)
    Accessible.role: Accessible.StaticText
    Accessible.name: description
    ToolTip.text: description
    ToolTip.visible: hover.hovered
    ToolTip.delay: 350
    HoverHandler { id: hover }

    Label {
        textFormat: Text.PlainText
        anchors.centerIn: parent
        text: root.status
        font.family: Format.uiFamily
        font.pixelSize: 12
        font.weight: Font.Bold
        color: theme.light ? Qt.darker(root.tone, 1.4) : root.tone
    }
}
