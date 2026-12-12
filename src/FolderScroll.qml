import QtQuick
import QtQuick.Controls

// Welcome and Settings can both outgrow a short window when the clone
// form expands. Keep its URL and action together when there is room.
Flickable {
    required property FolderSource form
    clip: true
    implicitHeight: contentHeight
    contentWidth: width
    contentHeight: contentItem.childrenRect.height
    boundsBehavior: Flickable.StopAtBounds
    ScrollBar.vertical: ScrollBar {}

    onContentHeightChanged: {
        if (form && form.source === "clone")
            contentY = Math.max(0, Math.min(form.y, contentHeight - height))
    }
}
