import QtQuick
import QtQuick.Controls
import "Format.js" as Format

// How a file changed, as a soft tinted badge: M, A, D, R, or U for a conflict.
Rectangle {
    id: root
    property string status: "M"
    readonly property color tone: status === "A" ? (theme.colors.green || "#9ece6a")
                                : status === "D" ? (theme.colors.red || "#f7768e")
                                : status === "R" ? (theme.colors.blue || "#7aa2f7")
                                : status === "U" ? (theme.colors.magenta || "#ad8ee6")
                                : (theme.colors.yellow || "#e0af68")
    implicitWidth: 20
    implicitHeight: 20
    radius: Math.min(4, theme.radius)
    color: Format.tint(tone, theme.light ? 0.16 : 0.15)
    border.color: Format.tint(tone, theme.light ? 0.33 : 0.3)
    border.width: 1

    Label {
        textFormat: Text.PlainText
        anchors.centerIn: parent
        text: root.status
        color: theme.light ? Qt.darker(root.tone, 1.3) : root.tone
        font.pixelSize: 11
        font.bold: true
    }
}
