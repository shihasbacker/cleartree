import QtQuick
import QtQuick.Controls
import QtQuick.Controls.Material
import QtQuick.Layouts
import "Format.js" as Format

// Shown while no folder is searched for repositories: on the first run, and
// after the last folder is removed. Closes once a folder is added.
Popup {
    id: root
    modal: true
    focus: true
    padding: 28
    // Nothing to show until a folder is picked, so it stays until then.
    closePolicy: Popup.NoAutoClose
    background: PopupFrame {}
    readonly property color muted: Format.muted(theme)
    readonly property bool rightToLeft: Qt.application.layoutDirection === Qt.RightToLeft

    onOpened: adder.reset()

    ColumnLayout {
        width: root.availableWidth
        spacing: 14
        LayoutMirroring.enabled: root.rightToLeft
        LayoutMirroring.childrenInherit: true

        Rectangle {
            Layout.alignment: Qt.AlignHCenter
            implicitWidth: 56
            implicitHeight: 56
            radius: 28
            color: Format.tint(theme.accent, theme.light ? 0.14 : 0.18)
            Label {
                anchors.centerIn: parent
                text: ""
                font.family: "JetBrainsMono Nerd Font"
                font.pixelSize: 24
                color: theme.accent
            }
        }
        Label {
            Layout.fillWidth: true
            horizontalAlignment: Text.AlignHCenter
            text: qsTr("Welcome to Branchyard")
            font.pixelSize: 20
            font.bold: true
            color: Format.fg(theme)
        }
        Label {
            Layout.fillWidth: true
            horizontalAlignment: Text.AlignHCenter
            text: qsTr("Pick a folder that holds your git repositories. Branchyard lists the ones on GitHub, and can show the others too. You can add more folders later in Settings.")
            wrapMode: Text.Wrap
            font.pixelSize: 13
            lineHeight: 1.25
            color: root.muted
        }
        Item { implicitHeight: 2 }
        FolderAdder {
            id: adder
            Layout.fillWidth: true
            browseFirst: true
        }

        // The look can be chosen right away; Settings has it too.
        Rectangle {
            Layout.fillWidth: true
            Layout.topMargin: 6
            implicitHeight: 1
            color: Format.borderSubtle(theme)
        }
        RowLayout {
            Layout.fillWidth: true
            Layout.topMargin: 2
            spacing: 12
            Label {
                Layout.fillWidth: true
                text: qsTr("Appearance")
                font.pixelSize: 12
                color: root.muted
            }
            AppearanceSwitch {
                compact: true
            }
        }
    }
}
