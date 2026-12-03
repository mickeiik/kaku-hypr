import QtQuick
import QtQuick.Layouts
import Quickshell

// The system panel's processes: the top 8 or all of them (settings), sorted by
// CPU, memory or GPU (click a column title), or one line per app (settings).
// Your own ones can be ended: ✕, then click again to confirm; one still there
// 3 s later can then be forced (SIGKILL). Memory is what each one uses alone (not
// shared libraries), so an app's lines add up. CPU is a share of the whole CPU,
// like the CPU graph.
ColumnLayout {
    id: root

    readonly property int rowHeight: Theme.fontSize + 12
    readonly property int maxRows: 14 // "all" scrolls past this
    readonly property bool hasGpu: SystemService.sample.gpu !== null

    // key -> { stage: "armed" | "sent" | "force", at: ms }: the ✕ being clicked
    property var ending: ({})
    property real now: Date.now()

    // All lines by key (pid, or name when grouped), sorted, and the ones shown
    readonly property var lines: {
        const uid = SystemService.info.uid;
        let list = SystemService.procs.map(p => ({
            key: String(p[0]), name: p[1], cpu: p[2], mem: p[3], gpu: p[4], count: 1,
            pids: p[5] === uid ? [p[0]] : [] // the ones we may end
        }));
        if (SystemService.groupByApp) {
            const groups = {};
            for (const l of list) {
                const g = groups[l.name];
                if (g) {
                    g.cpu += l.cpu;
                    g.mem += l.mem;
                    g.gpu += l.gpu;
                    g.count++;
                    g.pids = g.pids.concat(l.pids);
                } else {
                    groups[l.name] = Object.assign({}, l, { key: "app:" + l.name });
                }
            }
            list = Object.values(groups);
        }
        const k = SystemService.sortBy;
        list.sort((a, b) => b[k] - a[k] || b.cpu - a.cpu || b.mem - a.mem);
        return SystemService.allProcesses ? list : list.slice(0, 8);
    }
    readonly property var byKey: {
        const m = {};
        for (const l of lines)
            m[l.key] = l;
        return m;
    }

    function clickEnd(line) {
        const e = ending[line.key];
        const next = Object.assign({}, ending);
        if (!e) {
            next[line.key] = { stage: "armed", at: Date.now() };
        } else if (e.stage === "armed") {
            SystemService.end(line.pids, false);
            next[line.key] = { stage: "sent", at: Date.now() };
        } else if (e.stage === "force") {
            SystemService.end(line.pids, true);
            delete next[line.key];
        }
        ending = next;
    }

    // Confirmations expire after 4 s; an ended line still there after 3 s offers force
    function updateEnding() {
        let changed = false;
        const next = {};
        for (const key in ending) {
            const e = ending[key];
            const age = now - e.at;
            if (!byKey[key] || (e.stage !== "sent" && age > 4000)) {
                changed = true;
            } else if (e.stage === "sent" && age > 3000) {
                next[key] = { stage: "force", at: now };
                changed = true;
            } else {
                next[key] = e;
            }
        }
        if (changed)
            ending = next;
    }

    Layout.fillWidth: true
    spacing: 4

    Timer {
        interval: 500
        running: Object.keys(root.ending).length > 0
        repeat: true
        onTriggered: {
            root.now = Date.now();
            root.updateEnding();
        }
    }

    component SortTitle: Label {
        id: column

        property string title
        property string sortKey: ""
        readonly property bool sorted: SystemService.sortBy === sortKey

        text: (sorted ? "▾ " : "") + title
        color: sorted ? Theme.accent : sortMouse.containsMouse ? Theme.fg : Theme.muted
        font.pixelSize: Theme.fontSize - 3
        font.bold: sorted
        horizontalAlignment: Text.AlignRight

        MouseArea {
            id: sortMouse
            anchors.fill: parent
            enabled: column.sortKey !== ""
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onClicked: SystemService.setSortBy(column.sortKey)
        }
    }

    // Column titles: click to sort
    RowLayout {
        Layout.fillWidth: true
        Layout.rightMargin: list.scrollable ? 12 : 0
        spacing: 8

        Label {
            text: SystemService.groupByApp ? "App" : "Process"
            color: Theme.muted
            font.pixelSize: Theme.fontSize - 3
            Layout.fillWidth: true
        }
        SortTitle { title: "CPU"; sortKey: "cpu"; Layout.preferredWidth: 60 }
        SortTitle { title: "Memory"; sortKey: "mem"; Layout.preferredWidth: 72 }
        SortTitle { visible: root.hasGpu; title: "GPU"; sortKey: "gpu"; Layout.preferredWidth: 52 }
        Item { Layout.preferredWidth: 52 }
    }

    Label {
        visible: root.lines.length === 0
        text: "Reading…"
        color: Theme.muted
        font.pixelSize: Theme.fontSize - 2
    }

    Item {
        Layout.fillWidth: true
        Layout.preferredHeight: Math.min(root.lines.length, root.maxRows) * root.rowHeight

        ListView {
            id: list

            readonly property bool scrollable: contentHeight > height + 1

            anchors.fill: parent
            clip: true
            boundsBehavior: Flickable.StopAtBounds
            // Keys only: lines keep their place (and the scroll position stays) as
            // the numbers change; each line reads its numbers from byKey
            model: ScriptModel { values: root.lines.map(l => l.key) }

            delegate: Rectangle {
                id: row

                required property string modelData
                readonly property var line: root.byKey[modelData] ?? { name: "", cpu: 0, mem: 0, gpu: 0, count: 1, pids: [] }
                readonly property var end: root.ending[modelData] ?? null

                width: list.width - (list.scrollable ? 12 : 0)
                height: root.rowHeight
                color: hover.hovered ? Theme.bgAlt : "transparent"

                HoverHandler { id: hover }

                RowLayout {
                    anchors.fill: parent
                    anchors.leftMargin: 6
                    spacing: 8

                    Label {
                        text: row.line.name
                        textFormat: Text.PlainText
                        elide: Text.ElideRight
                        font.pixelSize: Theme.fontSize - 2
                        Layout.fillWidth: true
                    }
                    Label {
                        visible: row.line.count > 1
                        text: "×" + row.line.count
                        color: Theme.muted
                        font.pixelSize: Theme.fontSize - 3
                    }
                    Label {
                        text: SystemService.percent(row.line.cpu)
                        color: SystemService.levelColor(row.line.cpu, row.line.cpu < 1 ? Theme.muted : Theme.fg)
                        font.pixelSize: Theme.fontSize - 2
                        horizontalAlignment: Text.AlignRight
                        Layout.preferredWidth: 60
                    }
                    Label {
                        text: SystemService.bytes(row.line.mem)
                        font.pixelSize: Theme.fontSize - 2
                        horizontalAlignment: Text.AlignRight
                        Layout.preferredWidth: 72
                    }
                    Label {
                        visible: root.hasGpu
                        text: SystemService.percent(row.line.gpu)
                        color: row.line.gpu < 1 ? Theme.muted : Theme.fg
                        font.pixelSize: Theme.fontSize - 2
                        horizontalAlignment: Text.AlignRight
                        Layout.preferredWidth: 52
                    }

                    // ✕ → "End?" → (ended) … → "Force?" if it's still there
                    Item {
                        Layout.preferredWidth: 52
                        Layout.fillHeight: true

                        Rectangle {
                            visible: row.line.pids.length > 0 && (hover.hovered || row.end !== null)
                            anchors.right: parent.right
                            anchors.verticalCenter: parent.verticalCenter
                            width: row.end ? endLabel.implicitWidth + 12 : height
                            height: root.rowHeight - 6
                            color: row.end?.stage === "armed" || row.end?.stage === "force" ? Theme.red
                                : endMouse.containsMouse ? Theme.border : "transparent"

                            Icon {
                                visible: !row.end
                                anchors.centerIn: parent
                                text: "" // xmark
                                color: endMouse.containsMouse ? Theme.red : Theme.muted
                                font.pixelSize: Theme.fontSize - 3
                            }
                            Label {
                                id: endLabel
                                visible: !!row.end
                                anchors.centerIn: parent
                                text: row.end?.stage === "armed" ? "End?" : row.end?.stage === "force" ? "Force?" : "…"
                                color: row.end?.stage === "sent" ? Theme.muted : Theme.bg
                                font.pixelSize: Theme.fontSize - 3
                                font.bold: true
                            }
                            MouseArea {
                                id: endMouse
                                anchors.fill: parent
                                enabled: row.end?.stage !== "sent"
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onClicked: root.clickEnd(row.line)
                            }
                        }
                    }
                }
            }
        }

        // Scroll bar, as in the ntfy panel
        Rectangle {
            visible: list.scrollable
            anchors.right: parent.right
            width: 6
            height: parent.height
            color: Theme.card

            Rectangle {
                readonly property real ratio: list.visibleArea.heightRatio
                width: parent.width
                height: Math.max(24, parent.height * ratio)
                y: Math.max(0, Math.min(parent.height - height,
                    (parent.height - height) * list.visibleArea.yPosition / Math.max(0.001, 1 - ratio)))
                color: track.pressed || track.containsMouse ? Theme.accent : Theme.border
            }
            MouseArea {
                id: track
                anchors.fill: parent
                anchors.leftMargin: -4
                hoverEnabled: true
                function scrollTo(y) {
                    list.contentY = list.originY + Math.max(0, Math.min(1, y / height)) * (list.contentHeight - list.height);
                }
                onPressed: mouse => scrollTo(mouse.y)
                onPositionChanged: mouse => {
                    if (pressed)
                        scrollTo(mouse.y);
                }
            }
        }
    }
}
