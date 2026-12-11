import QtQuick

// Light, dark, or the system's look, as a segmented switch.
SegmentedSwitch {
    prefix: "appearance-"
    current: theme.mode
    options: [
        { value: "system", glyph: "", label: qsTr("System") },
        { value: "light", glyph: "", label: qsTr("Light") },
        { value: "dark", glyph: "", label: qsTr("Dark") }
    ]
    onPicked: value => theme.mode = value
}
