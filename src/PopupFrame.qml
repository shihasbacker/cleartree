import QtQuick
import QtQuick.Effects
import "Format.js" as Format

// Sample the workspace below the overlay so the panel never blurs itself.
Item {
    id: frame
    property Item backdrop
    // Material's Dialog rounds its header and footer by its background's radius.
    readonly property real radius: Math.max(10, Math.min(14, theme.radius))

    Repeater {
        model: 5
        Rectangle {
            required property int index
            anchors.fill: parent
            anchors.margins: -(index + 1) * 2
            anchors.topMargin: -(index + 1) * 2 + 5
            radius: frame.radius + (index + 1) * 2
            color: "black"
            opacity: (theme.light ? 0.032 : 0.11) * (5 - index) / 5
        }
    }

    // Blur just the area under the open list, at half resolution. Software
    // rendering gets an opaque panel with the same fine highlight.
    Loader {
        id: frost
        anchors.fill: parent
        active: frame.visible && !!frame.backdrop && frame.GraphicsInfo.api !== GraphicsInfo.Software
        sourceComponent: Item {
            ShaderEffectSource {
                id: sample
                sourceItem: frame.backdrop
                sourceRect: Qt.rect(frame.parent.x, frame.parent.y, frame.width, frame.height)
                textureSize: Qt.size(Math.ceil(frame.width / 2), Math.ceil(frame.height / 2))
                visible: false
            }
            Rectangle {
                id: mask
                anchors.fill: parent
                radius: frame.radius
                layer.enabled: true
                visible: false
            }
            MultiEffect {
                anchors.fill: parent
                source: sample
                autoPaddingEnabled: false
                blurEnabled: true
                blurMax: 36
                blurMultiplier: 0.25
                blur: 1
                maskEnabled: true
                maskSource: mask
            }
        }
    }
    Rectangle {
        anchors.fill: parent
        color: Format.tint(theme.background, frost.active ? 0.72 : 1)
        radius: frame.radius
        border.color: Format.inputBorder(theme)
    }
    Rectangle {
        visible: !!frame.backdrop
        anchors.fill: parent
        radius: frame.radius
        gradient: Gradient {
            GradientStop { position: 0; color: Format.tint(theme.accent, theme.light ? 0.05 : 0.10) }
            GradientStop { position: 0.55; color: Format.tint(theme.accent, 0.02) }
            GradientStop { position: 1; color: Format.tint(theme.accent, 0.05) }
        }
        Rectangle {
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.leftMargin: frame.radius
            anchors.rightMargin: frame.radius
            height: 1
            gradient: Gradient {
                orientation: Gradient.Horizontal
                GradientStop { position: 0; color: "transparent" }
                GradientStop { position: 0.28; color: Qt.rgba(1, 1, 1, theme.light ? 0.95 : 0.32) }
                GradientStop { position: 1; color: "transparent" }
            }
        }
    }
}
