import QtQuick
import QtQuick.Controls

// How a file changed, as a small colored letter: M, A, D, R, or U for a
// conflict.
Rectangle {
    id: root
    property string status: "M"
    readonly property color tone: status === "A" ? (theme.colors.green || "#9ece6a")
                                : status === "D" ? (theme.colors.red || "#f7768e")
                                : status === "R" ? (theme.colors.blue || "#7aa2f7")
                                : status === "U" ? (theme.colors.magenta || "#ad8ee6")
                                : (theme.colors.yellow || "#e0af68")
    implicitWidth: 18
    implicitHeight: 18
    radius: Math.min(4, theme.radius)
    color: "transparent"
    border.color: tone
    border.width: 1

    Label {
        anchors.centerIn: parent
        text: root.status
        color: root.tone
        font.pixelSize: 11
        font.bold: true
    }
}
