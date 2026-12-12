import QtQuick
import QtQuick.Controls

ActionMenu {
    id: menu
    property string path
    property string folder
    function showPath(file, x, y) {
        path = file
        folder = backend.currentPath
        popup(x, y)
    }
    Action {
        text: qsTr("Copy path")
        icon.name: "copy"
        onTriggered: backend.copyText(menu.path)
    }
    Action {
        text: qsTr("Copy full path")
        icon.name: "folder"
        onTriggered: backend.copyText(menu.folder + "/" + menu.path)
    }
}
