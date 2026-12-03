import QtQuick

// Live system use on the bar: what the system panel's settings pick (CPU,
// memory, GPU, CPU temperature, network speed), each colored when it's high.
// With none picked, just a chip icon, colored when the CPU or memory is busy.
// Click for the system panel (graphs, processes). Hidden when turned off in the
// panel's settings (the panel still opens with Ctrl+Shift+Esc or the launcher).
BarButton {
    id: root

    readonly property var s: SystemService.sample
    readonly property var show: SystemService.bar
    readonly property real busiest: Math.max(SystemService.cpu, SystemService.memPercent)

    // Fixed width numbers, so the bar doesn't shift as they change: padded after
    // the value, so it stays right next to its label (only 100% is wider)
    function pct(p) {
        return (Math.round(p) + "%").padEnd(3, " ");
    }

    readonly property var items: {
        const out = [];
        const temp = show.temp && s.cpu.temp !== null ? { text: s.cpu.temp + "°C", color: SystemService.tempColor(s.cpu.temp, Theme.fg) } : null;
        // The CPU temperature goes right after the CPU use (or alone after "CPU")
        if (show.cpu)
            out.push({ label: "CPU", text: pct(SystemService.cpu), color: SystemService.levelColor(SystemService.cpu, Theme.fg), extra: temp });
        else if (temp)
            out.push({ label: "CPU", text: temp.text, color: temp.color });
        if (show.mem)
            out.push({ label: "RAM", text: pct(SystemService.memPercent), color: SystemService.levelColor(SystemService.memPercent, Theme.fg) });
        if (show.gpu && s.gpu)
            out.push({ label: "GPU", text: pct(SystemService.gpu), color: SystemService.levelColor(SystemService.gpu, Theme.fg) });
        if (show.net)
            out.push({ label: "", text: "↓" + SystemService.rateShort(s.net.down).padEnd(5, " ") + "↑" + SystemService.rateShort(s.net.up).padEnd(4, " "), color: Theme.fg });
        return out;
    }

    visible: SystemService.onBar
    panel: "system"
    implicitWidth: content.implicitWidth + 20

    Row {
        id: content
        anchors.centerIn: parent
        spacing: 10

        Icon {
            visible: root.items.length === 0
            anchors.verticalCenter: parent.verticalCenter
            text: "" // microchip
            color: SystemService.levelColor(root.busiest, Theme.fg)
        }

        Repeater {
            model: root.items

            Row {
                id: item

                required property var modelData

                anchors.verticalCenter: parent?.verticalCenter
                spacing: 5

                Label {
                    visible: item.modelData.label !== ""
                    text: item.modelData.label
                    color: Theme.muted
                }
                Label {
                    text: item.modelData.text
                    color: item.modelData.color
                }
                Label {
                    visible: !!item.modelData.extra
                    text: item.modelData.extra?.text ?? ""
                    color: item.modelData.extra?.color ?? Theme.fg
                }
            }
        }
    }
}
