import QtQuick
import QtQuick.Controls
import "Format.js" as Format

// The line between two panes: one pixel to look at, fifteen pixels wide to
// grab (seven on each side of the line), brightening to the accent on hover
// or drag.
Item {
    id: handle
    property int inset: 0
    implicitWidth: 1
    implicitHeight: 1
    z: 100

    readonly property bool active: SplitHandle.pressed || SplitHandle.hovered

    // A generous grab zone extending equally to both sides of the visible line.
    containmentMask: Item {
        x: -7
        width: handle.width + 14
        height: handle.height
    }

    HoverHandler {
        cursorShape: Qt.SplitHCursor
    }

    // The 1px resting hairline, widening smoothly to a crisp 3px accent sash
    // while hovered or dragged.
    Rectangle {
        x: handle.active ? -1 : 0
        width: handle.active ? 3 : 1
        anchors.verticalCenter: parent.verticalCenter
        height: handle.active ? parent.height : parent.height - 2 * handle.inset
        color: handle.active ? theme.accent : Format.border(theme)

        Behavior on color { ColorAnimation { duration: 120 } }
    }
}
