import QtQuick
import QtQuick.Controls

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

    implicitWidth: 26
    implicitHeight: 26
    radius: width / 2
    color: Qt.rgba(tone.r, tone.g, tone.b, 0.22)

    Label {
        anchors.centerIn: parent
        text: root.name.trim().charAt(0).toUpperCase()
        color: root.tone
        font.pixelSize: Math.round(root.width * 0.46)
        font.bold: true
    }
}
