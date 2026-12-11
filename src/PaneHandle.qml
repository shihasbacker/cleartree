import QtQuick
import QtQuick.Controls

// The line between two panes: one pixel to look at, nine to grab, and the
// accent while it is being dragged.
Rectangle {
    id: handle
    implicitWidth: 1
    implicitHeight: 1
    color: SplitHandle.pressed || SplitHandle.hovered ? theme.accent : (theme.colors.selection || theme.background)
    // The mask is not part of the scene, so it takes the handle's own size.
    containmentMask: Item {
        x: -4
        width: handle.width + 8
        height: handle.height
    }
}
