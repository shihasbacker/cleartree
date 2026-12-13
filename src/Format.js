.pragma library

var uiFamily = Qt.fontFamilies().includes("Adwaita Sans") ? "Adwaita Sans" : "sans-serif"

// Match the apparent height of monospace code to the UI text at every pane width.
var bodySize = 14
var monoSize = 13

// "5 minutes ago" for a Unix time in seconds, against now in milliseconds;
// a date once it is a month old. Bindings pass the Omarchy language too, so
// they say it again in the new language when it changes.
function relative(seconds, now, language) {
    if (!seconds)
        return ""
    var minutes = Math.floor((now / 1000 - seconds) / 60)
    if (minutes < 1)
        return qsTr("just now")
    if (minutes < 60)
        return qsTr("%Ln minutes ago", "", minutes)
    var hours = Math.floor(minutes / 60)
    if (hours < 24)
        return qsTr("%Ln hours ago", "", hours)
    var days = Math.floor(hours / 24)
    if (days < 30)
        return qsTr("%Ln days ago", "", days)
    return new Date(seconds * 1000).toLocaleDateString(Qt.locale(), 1)
}

// A color at a fraction of its strength, for row and line backgrounds.
function tint(color, alpha) {
    return Qt.rgba(color.r, color.g, color.b, alpha)
}

// Linear blend between two colors: t = 0 returns a, t = 1 returns b.
function mix(a, b, t) {
    return Qt.rgba(
        a.r + (b.r - a.r) * t,
        a.g + (b.g - a.g) * t,
        a.b + (b.b - a.b) * t,
        a.a + (b.a - a.a) * t
    )
}

// Shared theme-derived roles so every pane, header, border and input stays
// crisp on both dark and light Omarchy themes without hard-coded colors.
function fg(theme) {
    return theme.light ? theme.foreground : (theme.colors.bright_foreground || theme.foreground)
}

function muted(theme) {
    return mix(theme.background, theme.foreground, theme.light ? 0.74 : 0.76)
}

function subtle(theme) {
    return mix(theme.background, theme.foreground, theme.light ? 0.60 : 0.62)
}

function scrim(theme) {
    return Qt.rgba(0, 0, 0, theme.light ? 0.22 : 0.42)
}

function chrome(theme) {
    if (theme.light)
        return mix(theme.background, theme.foreground, 0.045)
    return theme.colors.dark_background || mix(theme.background, Qt.rgba(0, 0, 0, 1), 0.25)
}

function panel(theme) {
    if (theme.light)
        return mix(theme.background, theme.foreground, 0.025)
    return mix(theme.background, chrome(theme), 0.55)
}

function inputBg(theme) {
    if (theme.light)
        return mix(theme.background, Qt.rgba(1, 1, 1, 1), 0.72)
    return theme.colors.darker_background || mix(theme.background, Qt.rgba(0, 0, 0, 1), 0.28)
}

function border(theme) {
    return tint(theme.foreground, theme.light ? 0.14 : 0.11)
}

function borderSubtle(theme) {
    return tint(theme.foreground, theme.light ? 0.08 : 0.06)
}

function inputBorder(theme) {
    return tint(theme.foreground, theme.light ? 0.20 : 0.16)
}

function hover(theme) {
    return tint(theme.foreground, theme.light ? 0.055 : 0.05)
}

function selected(theme) {
    return tint(theme.accent, theme.light ? 0.12 : 0.18)
}

// A repository's folder for a list heading, without the searched folder
// itself: "Documents/work/clients" reads "work / clients".
function folder(group) {
    var parts = String(group).split("/")
    if (parts.length > 1)
        parts.shift()
    return parts.join(" / ")
}

// The last part of a path.
function base(path) {
    return String(path).split("/").pop()
}

// A replacement is a run of deletions followed by a run of additions.
// Zip only within that run. A missing newline belongs to the preceding side.
function splitDiff(lines) {
    const rows = []
    for (let i = 0; i < lines.length;) {
        const line = lines[i]
        if (line.k !== "-" && line.k !== "+") {
            rows.push(line.k === "h" ? line : { left: line, right: line })
            ++i
            continue
        }
        const old = [], next = []
        while (i < lines.length && lines[i].k === "-") {
            old.push(lines[i++])
            if (i < lines.length && lines[i].k === "\\")
                old.push(lines[i++])
        }
        while (i < lines.length && lines[i].k === "+") {
            next.push(lines[i++])
            if (i < lines.length && lines[i].k === "\\")
                next.push(lines[i++])
        }
        for (let j = 0; j < Math.max(old.length, next.length); ++j)
            rows.push({ left: old[j], right: next[j] })
    }
    return rows
}
