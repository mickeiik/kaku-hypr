import QtQuick
import QtQuick.Layouts

// Live CPU, memory, GPU, disk and network use with a graph of the last minute
// each, and the processes using the most (SystemService). The gear chooses what
// the bar shows and how many processes are listed.
Popout {
    id: root

    property bool settings: false
    readonly property var s: SystemService.sample
    readonly property var h: SystemService.history
    readonly property var gpu: s.gpu
    readonly property var mounts: s.disk.mounts

    cardWidth: 480

    // The process list is only read while a system panel is open
    Component.onCompleted: SystemService.panels++
    Component.onDestruction: SystemService.panels--

    // "Read  1.2 MB/s" with a dot in its graph's color
    component RateRow: RowLayout {
        id: rateRow

        property string label
        property real value
        property color dot

        Layout.fillWidth: true
        spacing: 6

        Rectangle {
            implicitWidth: 8
            implicitHeight: 8
            color: rateRow.dot
        }
        Label {
            text: rateRow.label
            color: Theme.fgDim
            font.pixelSize: Theme.fontSize - 2
            Layout.fillWidth: true
        }
        Label {
            text: SystemService.rate(rateRow.value)
            font.pixelSize: Theme.fontSize - 1
            font.bold: true
        }
    }

    component Note: Label {
        color: Theme.muted
        font.pixelSize: Theme.fontSize - 3
        elide: Text.ElideRight
        Layout.fillWidth: true
    }

    RowLayout {
        Layout.fillWidth: true

        Label {
            text: root.settings ? "System settings" : "System"
            font.pixelSize: Theme.fontSize + 1
            font.bold: true
            Layout.fillWidth: true
        }
        Label {
            visible: !root.settings && root.s.uptime > 0
            text: "up " + SystemService.uptime(root.s.uptime)
            color: Theme.muted
            font.pixelSize: Theme.fontSize - 2
        }
        IconButton {
            icon: ""
            active: root.settings
            onClicked: root.settings = !root.settings
        }
    }

    SystemSettings {
        visible: root.settings
    }

    ColumnLayout {
        visible: !root.settings
        Layout.fillWidth: true
        spacing: 10

        // CPU: total, then each core
        SystemTile {
            title: "CPU"
            detail: [root.s.cpu.mhz > 0 ? (root.s.cpu.mhz / 1000).toFixed(1) + " GHz" : "",
                     root.s.cpu.temp !== null ? root.s.cpu.temp + "°C" : ""].filter(t => t).join(" · ")
            detailColor: SystemService.tempColor(root.s.cpu.temp ?? 0, Theme.muted)

            RowLayout {
                Layout.fillWidth: true

                Label {
                    text: Math.round(root.s.cpu.usage) + "%"
                    color: SystemService.levelColor(root.s.cpu.usage, Theme.fg)
                    font.pixelSize: Theme.fontSize * 1.6
                    font.bold: true
                }
                Note {
                    text: SystemService.info.cpu + (SystemService.info.cores ? " · " + SystemService.info.cores + " threads" : "")
                    horizontalAlignment: Text.AlignRight
                }
            }
            Sparkline {
                Layout.fillWidth: true
                implicitHeight: 44
                values: root.h.cpu
                max: 100
                color: Theme.accent
            }
            // One bar per core (thread)
            Row {
                id: cores

                readonly property int count: root.s.cpu.cores.length

                Layout.fillWidth: true
                Layout.preferredHeight: 16
                spacing: 2

                Repeater {
                    model: root.s.cpu.cores

                    Rectangle {
                        required property real modelData

                        width: (cores.width - cores.spacing * (cores.count - 1)) / Math.max(1, cores.count)
                        height: cores.height
                        color: Theme.bgAlt

                        Rectangle {
                            anchors.bottom: parent.bottom
                            width: parent.width
                            height: Math.max(1, parent.height * Math.min(100, parent.modelData) / 100)
                            color: SystemService.levelColor(parent.modelData, Theme.accent)
                        }
                    }
                }
            }
        }

        GridLayout {
            Layout.fillWidth: true
            columns: 2
            columnSpacing: 10
            rowSpacing: 10

            SystemTile {
                title: "Memory"
                detail: Math.round(SystemService.memPercent) + "%"
                detailColor: SystemService.levelColor(SystemService.memPercent, Theme.muted)

                RowLayout {
                    spacing: 6
                    Label {
                        text: SystemService.bytes(root.s.mem.used)
                        font.pixelSize: Theme.fontSize * 1.3
                        font.bold: true
                    }
                    Label {
                        text: "of " + SystemService.bytes(root.s.mem.total)
                        color: Theme.muted
                        font.pixelSize: Theme.fontSize - 2
                        Layout.alignment: Qt.AlignBaseline
                    }
                }
                Sparkline {
                    Layout.fillWidth: true
                    values: root.h.mem
                    max: 100
                    color: Theme.purple
                }
                Note { text: "Cache " + SystemService.bytes(Math.max(0, root.s.mem.cache)) }
                Note {
                    visible: root.s.mem.swapTotal > 0
                    text: "Swap " + SystemService.bytes(root.s.mem.swapUsed) + " of " + SystemService.bytes(root.s.mem.swapTotal)
                }
            }

            SystemTile {
                visible: root.gpu !== null
                title: "GPU"
                detail: root.gpu ? [root.gpu.temp !== null ? root.gpu.temp + "°C" : "",
                                    root.gpu.watts !== null ? root.gpu.watts + " W" : ""].filter(t => t).join(" · ") : ""
                detailColor: SystemService.tempColor(root.gpu?.temp ?? 0, Theme.muted)

                Label {
                    text: Math.round(root.gpu?.usage ?? 0) + "%"
                    color: SystemService.levelColor(root.gpu?.usage ?? 0, Theme.fg)
                    font.pixelSize: Theme.fontSize * 1.3
                    font.bold: true
                }
                Sparkline {
                    Layout.fillWidth: true
                    values: root.h.gpu
                    max: 100
                    color: Theme.green
                }
                Note {
                    visible: (root.gpu?.vramTotal ?? 0) > 0
                    text: "Video memory " + SystemService.bytes(root.gpu?.vramUsed ?? 0) + " of " + SystemService.bytes(root.gpu?.vramTotal ?? 0)
                }
                Note {
                    visible: (root.gpu?.mhz ?? 0) > 0
                    text: (root.gpu?.mhz ?? 0) + " MHz"
                }
                Note { text: SystemService.info.gpu }
            }

            SystemTile {
                title: "Disk"
                detail: root.s.disk.temp !== null ? root.s.disk.temp + "°C" : ""
                detailColor: SystemService.tempColor(root.s.disk.temp ?? 0, Theme.muted)

                RateRow { label: "Read"; value: root.s.disk.read; dot: Theme.orange }
                RateRow { label: "Write"; value: root.s.disk.write; dot: Theme.yellow }
                Sparkline {
                    Layout.fillWidth: true
                    values: root.h.diskRead
                    values2: root.h.diskWrite
                    color: Theme.orange
                    color2: Theme.yellow
                }
                Repeater {
                    model: root.mounts

                    Note {
                        required property var modelData
                        text: modelData.path + "  " + SystemService.bytes(modelData.used) + " of " + SystemService.bytes(modelData.total)
                        color: modelData.used / modelData.total >= 0.9 ? Theme.yellow : Theme.muted
                    }
                }
            }

            SystemTile {
                title: "Network"
                detail: root.s.net.iface === "" ? "Offline" : root.s.net.wifi ? "Wi-Fi" : "Ethernet"

                RateRow { label: "Down"; value: root.s.net.down; dot: Theme.cyan }
                RateRow { label: "Up"; value: root.s.net.up; dot: Theme.purple }
                Sparkline {
                    Layout.fillWidth: true
                    values: root.h.netDown
                    values2: root.h.netUp
                    color: Theme.cyan
                    color2: Theme.purple
                }
                Note {
                    visible: root.s.net.iface !== ""
                    text: root.s.net.iface
                }
            }
        }

        Separator {}

        ProcessList {}
    }
}
