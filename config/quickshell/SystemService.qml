pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io

// Live CPU, memory, GPU, disk and network use for the bar and the system panel,
// from sysmon.py (one reading a second, kept for the last minute so the panel's
// graphs are already filled when it opens). The process list is only read while
// the panel is open. With the bar button turned off in the settings, nothing runs
// until the panel is opened (Ctrl+Shift+Esc, the launcher), and it stops again
// when it's closed. Settings (what the bar shows, the process list) are saved in
// ~/.config/kaku/system.json.
Singleton {
    id: root

    readonly property string configFile: Quickshell.env("HOME") + "/.config/kaku/system.json"
    readonly property int historyLength: 60

    // What sysmon.py found once: names, core count, our uid (for "can end it")
    property var info: ({ cpu: "", cores: 0, gpu: "", uid: -1 })
    // The last reading (zeros until the first one)
    property var sample: ({
        cpu: { usage: 0, cores: [], mhz: 0, temp: null },
        mem: { total: 0, used: 0, cache: 0, swapTotal: 0, swapUsed: 0 },
        disk: { read: 0, write: 0, temp: null, mounts: [] },
        net: { down: 0, up: 0, iface: "", wifi: false },
        gpu: null,
        uptime: 0
    })
    property bool ready: false
    property var procs: []    // [pid, name, cpu %, memory, gpu %, uid], while the panel is open
    property var history: emptyHistory()

    // Settings
    readonly property var defaults: ({
        onBar: true,
        bar: { cpu: true, mem: false, gpu: false, temp: false, net: false },
        allProcesses: false,
        groupByApp: false,
        sortBy: "cpu"
    })
    property bool onBar: defaults.onBar // the bar button, and reading in the background
    property var bar: defaults.bar
    property bool configLoaded: false
    property bool allProcesses: defaults.allProcesses
    property bool groupByApp: defaults.groupByApp
    property string sortBy: defaults.sortBy

    // Open system panels: the process list is read while there's one
    property int panels: 0
    readonly property bool wantProcs: panels > 0
    readonly property bool active: configLoaded && (onBar || panels > 0)

    onActiveChanged: {
        if (active) {
            sampler.running = true;
        } else {
            sampler.running = false;
            // Old numbers would show as if they were live when it starts again
            history = emptyHistory();
            procs = [];
            ready = false;
        }
    }

    readonly property real cpu: sample.cpu.usage
    readonly property real memPercent: sample.mem.used / Math.max(1, sample.mem.total) * 100
    readonly property real gpu: sample.gpu?.usage ?? 0

    // Normal, then yellow from 70% and red from 90%
    function levelColor(percent, normal) {
        return percent >= 90 ? Theme.red : percent >= 70 ? Theme.yellow : normal;
    }

    function tempColor(celsius, normal) {
        return celsius >= 90 ? Theme.red : celsius >= 80 ? Theme.yellow : normal;
    }

    // 1024-based, as the file manager and free -h count: "812 MB", "8.7 GB", "1.2 TB"
    function bytes(n) {
        const units = ["B", "KB", "MB", "GB", "TB"];
        let i = 0;
        while (n >= 1000 && i < units.length - 1) {
            n /= 1024;
            i++;
        }
        return (i === 0 ? Math.round(n) : n < 10 ? n.toFixed(1) : Math.round(n)) + " " + units[i];
    }

    function rate(n) {
        return bytes(n) + "/s";
    }

    // Short form for the bar: "1.2M", "40K", "0"
    function rateShort(n) {
        return bytes(n).replace(/ ?B$/, "").replace(" ", "") || "0";
    }

    function percent(p) {
        return p < 10 && p > 0 ? p.toFixed(1) + "%" : Math.round(p) + "%";
    }

    function uptime(seconds) {
        const d = Math.floor(seconds / 86400);
        const h = Math.floor(seconds % 86400 / 3600);
        const m = Math.floor(seconds % 3600 / 60);
        return d > 0 ? d + " d " + h + " h" : h > 0 ? h + " h " + String(m).padStart(2, "0") + " min" : m + " min";
    }

    function emptyHistory() {
        const zeros = Array(historyLength).fill(0);
        return { cpu: zeros, mem: zeros, gpu: zeros, diskRead: zeros, diskWrite: zeros, netDown: zeros, netUp: zeros };
    }

    function push(list, value) {
        return list.slice(list.length - historyLength + 1).concat([value]);
    }

    function receive(line) {
        let d;
        try {
            d = JSON.parse(line);
        } catch (e) {
            return;
        }
        if (d.info) {
            info = d.info;
            return;
        }
        const h = history;
        history = {
            cpu: push(h.cpu, d.cpu.usage),
            mem: push(h.mem, d.mem.used / Math.max(1, d.mem.total) * 100),
            gpu: push(h.gpu, d.gpu?.usage ?? 0),
            diskRead: push(h.diskRead, d.disk.read),
            diskWrite: push(h.diskWrite, d.disk.write),
            netDown: push(h.netDown, d.net.down),
            netUp: push(h.netUp, d.net.up)
        };
        if (d.procs)
            procs = d.procs;
        else if (procs.length > 0)
            procs = [];
        sample = d;
        ready = true;
    }

    function sendProcs() {
        if (sampler.running)
            sampler.write(wantProcs ? "procs on\n" : "procs off\n");
    }

    onWantProcsChanged: sendProcs()

    // Ends a process (or an app's processes): SIGTERM, or SIGKILL with force
    function end(pids, force) {
        Quickshell.execDetached(["kill", force ? "-KILL" : "-TERM"].concat(pids.map(String)));
    }

    // ---- settings ----

    function setBar(key, on) {
        const next = Object.assign({}, bar);
        next[key] = on;
        bar = next;
        saveConfig();
    }

    function setOnBar(on) {
        onBar = on;
        saveConfig();
    }

    function setAllProcesses(on) {
        allProcesses = on;
        saveConfig();
    }

    function setGroupByApp(on) {
        groupByApp = on;
        saveConfig();
    }

    function setSortBy(key) {
        sortBy = key;
        saveConfig();
    }

    function applyConfig(text) {
        let c = {};
        try {
            c = JSON.parse(text || "{}") || {};
        } catch (e) {}
        const b = Object.assign({}, defaults.bar);
        for (const k in b)
            if (typeof c.bar?.[k] === "boolean")
                b[k] = c.bar[k];
        bar = b;
        onBar = typeof c.onBar === "boolean" ? c.onBar : defaults.onBar;
        allProcesses = typeof c.allProcesses === "boolean" ? c.allProcesses : defaults.allProcesses;
        groupByApp = typeof c.groupByApp === "boolean" ? c.groupByApp : defaults.groupByApp;
        sortBy = ["cpu", "mem", "gpu"].indexOf(c.sortBy) !== -1 ? c.sortBy : defaults.sortBy;
        configLoaded = true;
    }

    function saveConfig() {
        const c = { onBar: onBar, bar: bar, allProcesses: allProcesses, groupByApp: groupByApp, sortBy: sortBy };
        Quickshell.execDetached(["sh", "-c", 'mkdir -p "$(dirname "$1")" && printf "%s\\n" "$2" > "$1.tmp" && mv "$1.tmp" "$1"',
            "system-config", configFile, JSON.stringify(c, null, 2)]);
        reloadConfig.restart();
    }

    Process {
        id: sampler

        command: ["python3", "-I", Quickshell.shellPath("sysmon.py")]
        stdinEnabled: true
        stdout: SplitParser {
            onRead: line => root.receive(line)
        }
        onRunningChanged: {
            if (running)
                root.sendProcs();
            else if (root.active)
                restart.start(); // it shouldn't stop; try again shortly
        }
    }

    Timer {
        id: restart
        interval: 5000
        onTriggered: sampler.running = root.active
    }

    // Also re-read when the file changes (a dotfiles sync, an edit)
    Timer {
        id: reloadConfig
        interval: 300
        onTriggered: config.reload()
    }

    FileView {
        id: config
        path: root.configFile
        watchChanges: true
        printErrors: false
        onFileChanged: reload()
        onLoaded: root.applyConfig(text())
        onLoadFailed: root.applyConfig("{}")
    }
}
