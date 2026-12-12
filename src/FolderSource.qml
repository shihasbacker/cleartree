import QtQuick
import QtQuick.Layouts

// Where repositories come from: a folder already on disk, searched for the
// ones inside it, or a repository cloned from a URL into a folder.
ColumnLayout {
    id: root
    spacing: 12
    // The welcome dialog's buttons are the ones to press first.
    property bool primary: false
    property string source: "local"

    function reset() {
        source = "local"
        local.reset()
        clone.reset()
    }

    SegmentedSwitch {
        objectName: "folderSource"
        Layout.fillWidth: true
        compact: root.primary
        prefix: "source-"
        current: root.source
        options: [
            { value: "local", icon: "folder", label: qsTr("Local folder") },
            { value: "clone", icon: "git", label: qsTr("Clone from URL") }
        ]
        onPicked: value => {
            root.source = value
            if (value === "clone")
                clone.focusUrl()
        }
    }
    FolderAdder {
        id: local
        Layout.fillWidth: true
        visible: root.source === "local"
        browseFirst: root.primary
    }
    CloneAdder {
        id: clone
        Layout.fillWidth: true
        visible: root.source === "clone"
    }
}
