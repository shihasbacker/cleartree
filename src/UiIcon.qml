import QtQuick
import QtQuick.Shapes

// Draw the small controls on one 24-unit grid so their size and baseline
// don't depend on which icon fonts the desktop has installed.
Item {
    id: icon
    required property string name
    property color color: theme.foreground
    property int size: 18
    property real strokeWidth: 1.8
    implicitWidth: size
    implicitHeight: size

    Shape {
        anchors.centerIn: parent
        width: 24
        height: 24
        scale: icon.size / 24
        preferredRendererType: Shape.CurveRenderer
        ShapePath {
            strokeColor: icon.name === "git" ? "transparent" : icon.color
            strokeWidth: icon.name === "git" ? -1 : icon.strokeWidth
            fillColor: icon.name === "git" || icon.name === "pinned" ? icon.color : "transparent"
            fillRule: ShapePath.OddEvenFill
            capStyle: ShapePath.RoundCap
            joinStyle: ShapePath.RoundJoin
            PathSvg {
                path: {
                    switch (icon.name) {
                    case "warning": return "M10.4 4 Q12 1 13.6 4 L22 19 Q23 21 20.5 21 H3.5 Q1 21 2 19 Z M12 9 V13.5 M12 17 h0.1"
                    case "history": return "M3 5 V10 H8 M3 10 A9 9 0 1 1 4 16 M12 7 V12 L15.5 14"
                    case "changes": return "M4 3 H20 V21 H4 Z M9 8 H15 M12 5 V11 M9 16 H15"
                    case "unified": return "M3 4 H21 V20 H3 Z M3 12 H21"
                    case "split": return "M3 4 H21 V20 H3 Z M12 4 V20"
                    case "keyboard": return "M4 5 H20 Q22 5 22 7 V17 Q22 19 20 19 H4 Q2 19 2 17 V7 Q2 5 4 5 Z M6 9 h.1 M10 9 h.1 M14 9 h.1 M18 9 h.1 M6 12 h.1 M10 12 h.1 M14 12 h.1 M18 12 h.1 M9 15.5 H15"
                    case "settings": return "M10 2 H14 L15 5 L17 6 L20 5.5 L22 9 L20 11 V13 L22 15 L20 18.5 L17 18 L15 19 L14 22 H10 L9 19 L7 18 L4 18.5 L2 15 L4 13 V11 L2 9 L4 5.5 L7 6 L9 5 Z M15.5 12 A3.5 3.5 0 1 1 8.5 12 A3.5 3.5 0 1 1 15.5 12"
                    case "document": return "M5 2.5 H14 L19 7.5 V21.5 H5 Z M14 3 V8 H19 M8.5 12 H15.5 M8.5 16 H13"
                    case "braces": return "M9 3 Q6 3 6 6 V9 Q6 12 3 12 Q6 12 6 15 V18 Q6 21 9 21 M15 3 Q18 3 18 6 V9 Q18 12 21 12 Q18 12 18 15 V18 Q18 21 15 21"
                    case "image": return "M3 4 H21 V20 H3 Z M3 17 L8 12 L12 16 L16 11 L21 16 M11 9 A1.4 1.4 0 1 1 8.2 9 A1.4 1.4 0 1 1 11 9"
                    case "folder": return "M2 6 Q2 4 4 4 H9 L12 7 H20 Q22 7 22 9 V18 Q22 20 20 20 H4 Q2 20 2 18 Z M2 10 H22"
                    case "git": return "M10.6 1.6 Q12 .2 13.4 1.6 L22.4 10.6 Q23.8 12 22.4 13.4 L13.4 22.4 Q12 23.8 10.6 22.4 L1.6 13.4 Q.2 12 1.6 10.6 L7.1 5.1 L10 8 A2.2 2.2 0 0 0 11 11 V15 A2.2 2.2 0 1 0 13 15 V11 L14.5 12.5 A2.2 2.2 0 1 0 16 11 L14 9 A2.2 2.2 0 0 0 11.5 6.5 L8.6 3.6 Z"
                    case "link": return "M10 14 L14 10 M9 9 L5 13 A4.25 4.25 0 0 0 11 19 L14 16 M10 8 L13 5 A4.25 4.25 0 0 1 19 11 L16 14"
                    case "search": return "M17 10 A7 7 0 1 1 3 10 A7 7 0 1 1 17 10 M15 15 L21 21"
                    case "system": return "M4 3.5 H20 Q22 3.5 22 5.5 V15 Q22 17 20 17 H4 Q2 17 2 15 V5.5 Q2 3.5 4 3.5 Z M12 17 V21 M8 21 H16"
                    case "light": return "M16.5 12 A4.5 4.5 0 1 1 7.5 12 A4.5 4.5 0 1 1 16.5 12 M12 2 V4 M12 20 V22 M2 12 H4 M20 12 H22 M5 5 L6.5 6.5 M17.5 17.5 L19 19 M5 19 L6.5 17.5 M17.5 6.5 L19 5"
                    case "dark": return "M20.8 14.2 A9 9 0 1 1 9.8 3.2 A8.5 8.5 0 0 0 20.8 14.2 Z"
                    case "repository": return "M4 18 V5 Q4 2.5 6.5 2.5 H20 V21 H16 M20 15.5 H6.5 A2.75 2.75 0 0 0 6.5 21 M9 15.5 V22 L11.5 20 L14 22 V15.5"
                    case "commit": return "M2 12 H7 M17 12 H22 M17 12 A5 5 0 1 1 7 12 A5 5 0 1 1 17 12"
                    case "archive": return "M3 4 H21 V8 H3 Z M5 8 V18 Q5 20 7 20 H17 Q19 20 19 18 V8 M10 12 H14"
                    case "restore": return "M3 5 V11 H9 M3 11 L7 7 A8 8 0 1 1 7 18"
                    case "trash": return "M3 6 H21 M9 6 V3 H15 V6 M5 6 L6 19 Q6 21 8 21 H16 Q18 21 18 19 L19 6 M10 10 V17 M14 10 V17"
                    case "branch": return "M6 3 V15 M6 15 C6 10 18 15 18 8 M9 18 A3 3 0 1 1 3 18 A3 3 0 1 1 9 18 M21 5 A3 3 0 1 1 15 5 A3 3 0 1 1 21 5"
                    case "refresh": return "M3 4 V10 H9 M3 10 A9.3 9.3 0 0 1 20 7 M21 20 V14 H15 M21 14 A9.3 9.3 0 0 1 4 17"
                    case "up": return "M12 21 V3 M5 10 L12 3 L19 10"
                    case "down": return "M12 3 V21 M5 14 L12 21 L19 14"
                    case "chevron": return "M6 9 L12 15 L18 9"
                    case "close": return "M6 6 L18 18 M18 6 L6 18"
                    case "copy": return "M10 8 H19 Q21 8 21 10 V19 Q21 21 19 21 H10 Q8 21 8 19 V10 Q8 8 10 8 Z M4 16 Q3 16 3 14 V5 Q3 3 5 3 H14 Q16 3 16 5"
                    case "editor": return "M8 6 L2 12 L8 18 M16 6 L22 12 L16 18 M14 4 L10 20"
                    case "terminal": return "M4 6 L10 12 L4 18 M12 18 H21"
                    case "more": return "M5 12 h0.5 M12 12 h0.5 M19 12 h0.5"
                    case "pin":
                    case "pinned": return "M14 3 L21 10 L18 11 L14.5 14.5 L14 19 L5 10 L9.5 9.5 L13 6 Z M9.5 14.5 L3 21"
                    case "check": return "M4.5 12 L9.5 17 L19.5 6.5"
                    case "minus": return "M5 12 H19"
                    default: return ""
                    }
                }
            }
        }
    }
}
