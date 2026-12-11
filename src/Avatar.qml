import QtQuick
import QtQuick.Controls
import "Format.js" as Format

// An author's initial on a color picked from their name, so the same
// person always looks the same.
Rectangle {
    id: root
    property string name
    readonly property var tones: [theme.colors.blue, theme.colors.green, theme.colors.magenta, theme.colors.cyan,
                                  theme.colors.yellow, theme.colors.orange, theme.colors.red]
    readonly property color tone: {
        let hash = 0
        for (let i = 0; i < name.length; ++i)
            hash = (hash * 31 + name.charCodeAt(i)) % 9973
        return tones[hash % tones.length] || theme.accent
    }

    implicitWidth: 20
    implicitHeight: 20
    radius: width / 2
    color: Format.tint(tone, theme.light ? 0.18 : 0.22)
    border.width: 1
    border.color: Format.tint(tone, theme.light ? 0.34 : 0.36)

    Label {
        textFormat: Text.PlainText
        anchors.centerIn: parent
        text: root.name.trim().charAt(0).toUpperCase()
        color: root.tone
        font.pixelSize: Math.max(9, Math.round(root.width * 0.5))
        font.bold: true
    }
}
