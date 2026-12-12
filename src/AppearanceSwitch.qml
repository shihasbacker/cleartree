import QtQuick

// Light, dark, or the system's look, as a segmented switch.
SegmentedSwitch {
    prefix: "appearance-"
    current: theme.mode
    options: [
        { value: "system", label: qsTr("System") },
        { value: "light", label: qsTr("Light") },
        { value: "dark", label: qsTr("Dark") }
    ]
    onPicked: value => theme.mode = value
}
