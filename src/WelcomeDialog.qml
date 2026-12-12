import QtQuick
import QtQuick.Controls
import QtQuick.Controls.Material
import QtQuick.Layouts
import "Format.js" as Format

// Shown while no folder is searched for repositories: on the first run, and
// after the last folder is removed. Closes once a folder is added, or a
// clone has made one.
Popup {
    id: root
    modal: true
    focus: true
    padding: 28
    // Nothing to show until a folder is picked, so it stays until then.
    closePolicy: Popup.NoAutoClose
    background: PopupFrame { backdrop: root.parent }
    Overlay.modal: Rectangle { color: Format.scrim(theme) }
    height: Math.min(implicitHeight, parent.height - 24)
    readonly property color muted: Format.muted(theme)
    readonly property bool rightToLeft: Qt.application.layoutDirection === Qt.RightToLeft

    onOpened: {
        source.reset()
        scroll.contentY = 0
    }

    contentItem: FolderScroll {
        id: scroll
        form: source

        ColumnLayout {
            width: scroll.width
            spacing: 14
            LayoutMirroring.enabled: root.rightToLeft
            LayoutMirroring.childrenInherit: true

            Rectangle {
                Layout.alignment: Qt.AlignHCenter
                implicitWidth: 56
                implicitHeight: 56
                radius: 28
                color: Format.tint(theme.accent, theme.light ? 0.14 : 0.18)
                UiIcon {
                    anchors.centerIn: parent
                    name: "folder"
                    size: 26
                    color: theme.accent
                }
            }
            Label {
                textFormat: Text.PlainText
                Layout.fillWidth: true
                horizontalAlignment: Text.AlignHCenter
                text: qsTr("Welcome to Cleartree")
                font.pixelSize: 20
                font.weight: Font.DemiBold
                color: Format.fg(theme)
            }
            Label {
                textFormat: Text.PlainText
                Layout.fillWidth: true
                horizontalAlignment: Text.AlignHCenter
                text: qsTr("Pick a folder that holds your git repositories, or clone one from its URL. Cleartree lists the ones on GitHub, and can show the others too. You can add more folders later in Settings.")
                wrapMode: Text.Wrap
                font.pixelSize: 13
                lineHeight: 1.25
                color: root.muted
            }
            Item { implicitHeight: 2 }
            FolderSource {
                id: source
                Layout.fillWidth: true
                primary: true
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
                    textFormat: Text.PlainText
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
}
