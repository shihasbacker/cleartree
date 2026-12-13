import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import "Format.js" as Format

// One of the toolbar segments across the top: an icon, a small caption above
// a bold value, and a caret when it opens a list.
Item {
    id: root
    property string iconName
    property string caption
    property string value
    property bool dropdown: true
    property bool open: false
    property int ahead: 0
    property int behind: 0
    signal clicked()
    signal contextRequested()

    implicitHeight: 62

    // Blending a translucent hover color into an opaque open color creates a
    // bright intermediate frame. Keep one tint throughout the click.
    Rectangle {
        anchors.fill: parent
        color: Format.hover(theme)
        opacity: root.open || area.containsMouse ? 1 : 0
        Behavior on opacity { NumberAnimation { duration: 100 } }
    }

    RowLayout {
        anchors.fill: parent
        anchors.leftMargin: root.width < 180 ? 8 : root.width < 220 ? 12 : 18
        anchors.rightMargin: root.width < 180 ? 6 : root.width < 220 ? 10 : 16
        spacing: root.width < 180 ? 5 : root.width < 220 ? 8 : 12
        opacity: root.enabled ? 1.0 : 0.45

        Rectangle {
            readonly property color tone: root.iconName === "branch" ? theme.colors.magenta
                                       : root.dropdown ? theme.accent : theme.colors.green
            implicitWidth: root.width < 200 ? 20 : 34
            implicitHeight: implicitWidth
            radius: 10
            color: width < 30 ? "transparent" : Format.tint(tone, 0.12)
            UiIcon {
                anchors.centerIn: parent
                name: root.iconName
                size: 19
                color: parent.tone
            }
        }
        ColumnLayout {
            Layout.fillWidth: true
            spacing: 2
            Label {
                textFormat: Text.PlainText
                Layout.fillWidth: true
                text: root.caption
                font.pixelSize: 12
                color: Format.muted(theme)
                elide: Text.ElideRight
            }
            RowLayout {
                Layout.fillWidth: true
                spacing: 6
                Label {
                    textFormat: Text.PlainText
                    Layout.fillWidth: true
                    text: root.value
                    font.pixelSize: root.width < 180 ? 14 : 15
                    font.weight: Font.DemiBold
                    color: Format.fg(theme)
                    elide: Text.ElideRight
                }
                Pill {
                    visible: root.behind > 0
                    text: "↓" + root.behind
                    tone: theme.colors.blue || theme.accent
                }
                Pill {
                    visible: root.ahead > 0
                    text: "↑" + root.ahead
                    tone: theme.colors.green || theme.accent
                }
            }
        }
        UiIcon {
            visible: root.dropdown
            name: "chevron"
            rotation: root.open ? 180 : 0
            size: 16
            color: root.open ? theme.accent : Format.muted(theme)
            Layout.alignment: Qt.AlignVCenter
        }
    }

    MouseArea {
        id: area
        anchors.fill: parent
        hoverEnabled: true
        acceptedButtons: Qt.LeftButton | Qt.RightButton
        cursorShape: root.enabled ? Qt.PointingHandCursor : Qt.ArrowCursor
        // Pressing outside an open list closes it before this press arrives,
        // so a click on the button of an open list would open it again.
        // Remember the list was open, and let that click only close it.
        property bool wasOpen: false
        onPressed: wasOpen = root.open || Date.now() - root.closedAt < 300
        onClicked: mouse => {
            if (mouse.button === Qt.RightButton)
                root.contextRequested()
            else if (!wasOpen || root.open)
                root.clicked()
            wasOpen = false
        }
    }
    property double closedAt: 0
    onOpenChanged: if (!open) closedAt = Date.now()
}
