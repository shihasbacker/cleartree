import QtQuick
import QtQuick.Controls.Basic as Basic
import QtQuick.Layouts
import "Format.js" as Format

Basic.Menu {
    id: menu
    padding: 6
    margins: 6
    implicitWidth: Math.min(320, Math.max(216, implicitContentWidth + 12))
    // Menus can extend beyond their pane. Sample the content below the overlay.
    background: PopupFrame { backdrop: Basic.ApplicationWindow.contentItem }
    delegate: Basic.MenuItem {
        id: entry
        implicitHeight: 34
        horizontalPadding: 10
        hoverEnabled: true
        background: Rectangle {
            radius: 6
            color: entry.highlighted ? Format.selected(theme) : "transparent"
        }
        contentItem: RowLayout {
            spacing: 10
            opacity: entry.enabled ? 1 : 0.5
            UiIcon {
                name: entry.icon.name
                size: 16
                color: entry.highlighted ? theme.accent : Format.muted(theme)
            }
            Basic.Label {
                textFormat: Text.PlainText
                Layout.fillWidth: true
                text: entry.text
                elide: Text.ElideRight
                color: Format.fg(theme)
                font.pixelSize: 14
            }
        }
    }
}
