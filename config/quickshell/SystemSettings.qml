import QtQuick
import QtQuick.Layouts

// The system panel's settings (SystemService): what the bar shows, and the
// process list. Saved right away.
ColumnLayout {
    id: root

    readonly property var bar: SystemService.bar

    Layout.fillWidth: true
    spacing: 10

    SectionLabel { text: "Bar" }

    ToggleRow { text: "Show on the bar"; checked: SystemService.onBar; onToggled: SystemService.setOnBar(!checked) }

    Label {
        visible: !SystemService.onBar
        text: "Off: nothing is read while this panel is closed, so it uses no CPU then. Open it with Ctrl+Shift+Esc or System monitor in the launcher."
        color: Theme.muted
        font.pixelSize: Theme.fontSize - 3
        wrapMode: Text.Wrap
        Layout.fillWidth: true
    }

    // What it shows, in the bar's order
    ColumnLayout {
        visible: SystemService.onBar
        Layout.fillWidth: true
        spacing: 10

        ToggleRow { text: "CPU use"; checked: root.bar.cpu; onToggled: SystemService.setBar("cpu", !checked) }
        ToggleRow { text: "CPU temperature"; checked: root.bar.temp; onToggled: SystemService.setBar("temp", !checked) }
        ToggleRow { text: "Memory use"; checked: root.bar.mem; onToggled: SystemService.setBar("mem", !checked) }
        ToggleRow {
            visible: SystemService.sample.gpu !== null
            text: "GPU use"
            checked: root.bar.gpu
            onToggled: SystemService.setBar("gpu", !checked)
        }
        ToggleRow { text: "Network speed"; checked: root.bar.net; onToggled: SystemService.setBar("net", !checked) }

        Label {
            text: "With none, the bar shows a chip icon, yellow or red when the CPU or memory is busy."
            color: Theme.muted
            font.pixelSize: Theme.fontSize - 3
            wrapMode: Text.Wrap
            Layout.fillWidth: true
        }
    }

    SectionLabel { text: "Processes" }

    RowLayout {
        Layout.fillWidth: true
        spacing: 6

        SegmentButton {
            text: "Top 8"
            padding: 6
            selected: !SystemService.allProcesses
            onClicked: SystemService.setAllProcesses(false)
        }
        SegmentButton {
            text: "All"
            padding: 6
            selected: SystemService.allProcesses
            onClicked: SystemService.setAllProcesses(true)
        }
    }

    ToggleRow {
        text: "One line per app"
        checked: SystemService.groupByApp
        onToggled: SystemService.setGroupByApp(!checked)
    }

    Label {
        text: "Saved in ~/.config/kaku/system.json."
        color: Theme.muted
        font.pixelSize: Theme.fontSize - 3
        wrapMode: Text.Wrap
        Layout.fillWidth: true
    }
}
