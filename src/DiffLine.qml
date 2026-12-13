import QtQuick
import QtQuick.Controls
import Cleartree 1.0
import "Format.js" as Format

// One code cell, either a full unified line or one side of a split row.
// Both cells start at the top even when just one of them wraps.
Rectangle {
    id: cell
    required property var line
    required property int numberWidth
    property bool split: false
    property bool rightSide: false
    readonly property bool added: line?.k === "+"
    readonly property bool removed: line?.k === "-"
    readonly property bool hunk: line?.k === "h"
    readonly property color tone: added ? theme.colors.green : removed ? theme.colors.red
                                : hunk ? theme.colors.blue : theme.foreground
    implicitHeight: hunk ? Math.max(36, content.implicitHeight + 16)
                         : Math.max(26, content.implicitHeight + 6)
    color: !line ? Format.chrome(theme)
         : added || removed ? Format.tint(tone, theme.light ? 0.095 : 0.09)
         : hunk ? Format.tint(tone, 0.085) : "transparent"

    Rectangle {
        id: gutter
        width: cell.numberWidth * (cell.split ? 1 : 2)
        height: parent.height
        color: cell.added || cell.removed || cell.hunk ? Format.tint(cell.tone, 0.10)
             : Format.tint(theme.foreground, 0.025)
        Rectangle {
            anchors.right: parent.right
            width: 1
            height: parent.height
            color: Format.tint(cell.tone, cell.added || cell.removed || cell.hunk ? 0.24 : 0.07)
        }
        UiIcon {
            visible: cell.hunk
            anchors.centerIn: parent
            name: "more"
            color: cell.tone
        }
        component LineNumber: Label {
            required property int number
            property bool changed
            textFormat: Text.PlainText
            width: cell.numberWidth
            rightPadding: 8
            topPadding: 5
            horizontalAlignment: Text.AlignRight
            text: number > 0 ? number : ""
            color: changed ? cell.tone : Format.subtle(theme)
            font.family: "monospace"
            font.pixelSize: 12
        }
        Row {
            LineNumber {
                visible: !cell.rightSide
                number: cell.line?.o || 0
                changed: cell.removed
            }
            LineNumber {
                visible: !cell.split || cell.rightSide
                number: cell.line?.n || 0
                changed: cell.added
            }
        }
    }
    Label {
        id: sign
        textFormat: Text.PlainText
        anchors.left: gutter.right
        width: cell.split ? 20 : 24
        anchors.baseline: content.baseline
        horizontalAlignment: Text.AlignHCenter
        text: cell.removed ? "−" : cell.added ? "+" : ""
        color: cell.tone
        font.family: "monospace"
        font.pixelSize: Format.monoSize
        font.bold: true
    }
    TextEdit {
        id: content
        readOnly: true
        activeFocusOnPress: false
        selectByMouse: false
        activeFocusOnTab: false
        anchors.left: sign.right
        anchors.right: parent.right
        anchors.rightMargin: cell.split ? 8 : 14
        y: cell.hunk ? 8 : 3
        text: cell.line?.t || ""
        textFormat: TextEdit.PlainText
        wrapMode: TextEdit.Wrap
        color: cell.hunk ? Format.mix(cell.tone, theme.foreground, 0.35)
             : cell.line?.k === "\\" ? Format.muted(theme) : Format.fg(theme)
        font.family: "monospace"
        font.pixelSize: Format.monoSize

        DiffHighlighter {
            target: cell.line?.spans ? content.textDocument : null
            spans: cell.line?.spans || []
            tint: Format.tint(cell.tone, 0.23)
        }
    }
}
