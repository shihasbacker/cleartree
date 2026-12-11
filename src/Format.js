.pragma library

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
