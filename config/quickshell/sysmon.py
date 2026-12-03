#!/usr/bin/python3
"""System monitor sampler for SystemService.qml.

Prints one JSON line per second on stdout:
  {"info": {...}}  first, then what doesn't change (CPU and GPU names, core count...)
  {"cpu": ..., "mem": ..., "gpu": ..., "disk": ..., "net": ...}  every second
With "procs on" written on stdin, samples also carry "procs": every process (kernel
threads left out) as [pid, name, cpu %, memory bytes, gpu %, uid]. "procs off" stops
it: the process scan is the only costly part, so it only runs while the panel is open.

Everything comes from /proc and /sys, nothing needs root. GPU usage is the driver's
busy % when it has one (amdgpu); otherwise (Intel) it's added up from the GPU time
each app's DRM file reports (/proc/<pid>/fdinfo), like nvtop and intel_gpu_top do.
"""

import json
import os
import select
import sys
import time

CLK = os.sysconf("SC_CLK_TCK")
PAGE = os.sysconf("SC_PAGE_SIZE")
NCPU = os.cpu_count() or 1
PF_KTHREAD = 0x00200000
UID = os.getuid()


def read(path, default=""):
    try:
        with open(path) as f:
            return f.read().strip()
    except OSError:
        return default


def read_int(path, default=0):
    try:
        return int(read(path))
    except ValueError:
        return default


# ---- static info --------------------------------------------------------------

def cpu_model():
    for line in read("/proc/cpuinfo").splitlines():
        if line.startswith("model name"):
            # "AMD Ryzen 7 7700X 8-Core Processor" -> "AMD Ryzen 7 7700X",
            # "11th Gen Intel(R) Core(TM) i7-1165G7 @ 2.80GHz" -> "11th Gen Intel Core i7-1165G7"
            name = line.split(":", 1)[1].split(" @ ")[0].split(" with ")[0]
            name = name.replace("(R)", "").replace("(TM)", "")
            return " ".join(w for w in name.split() if not w.endswith("-Core") and w not in ("Processor", "CPU"))
    return "CPU"


def pci_name(vendor, device):
    """Marketing name from hwdata's pci.ids: the part in brackets when there is one."""
    vendor = vendor.lower().removeprefix("0x")
    device = device.lower().removeprefix("0x")
    for path in ("/usr/share/hwdata/pci.ids", "/usr/share/misc/pci.ids"):
        try:
            with open(path, encoding="utf-8", errors="replace") as f:
                in_vendor = False
                for line in f:
                    if line.startswith("#") or not line.strip():
                        continue  # comments also sit inside a vendor's devices
                    if not line.startswith("\t"):
                        in_vendor = line.startswith(vendor + "  ")
                    elif in_vendor and line.startswith("\t" + device + "  "):
                        name = line.strip()[len(device):].strip()
                        if "[" in name and name.endswith("]"):
                            name = name[name.rindex("[") + 1:-1]
                        return name
        except OSError:
            continue
    return ""


def hwmon_dirs(base):
    try:
        return [os.path.join(base, d) for d in sorted(os.listdir(base))]
    except OSError:
        return []


def find_gpus():
    gpus = []
    for card in sorted(os.listdir("/sys/class/drm")):
        if not card.startswith("card") or "-" in card:
            continue
        dev = os.path.join("/sys/class/drm", card, "device")
        driver = os.path.basename(os.path.realpath(os.path.join(dev, "driver")))
        if not driver:
            continue
        hwmons = hwmon_dirs(os.path.join(dev, "hwmon"))
        gpus.append({
            "card": os.path.join("/sys/class/drm", card),
            "dev": dev,
            "pdev": os.path.basename(os.path.realpath(dev)),
            "driver": driver,
            "hwmon": hwmons[0] if hwmons else "",
            "name": pci_name(read(dev + "/vendor"), read(dev + "/device")) or driver,
            "vram": read_int(dev + "/mem_info_vram_total"),
        })
    # The main one: the most video memory (a graphics card over the CPU's own)
    gpus.sort(key=lambda g: -g["vram"])
    return gpus


def find_cpu_temp():
    """Path of the CPU package temperature, '' if there's none."""
    for h in hwmon_dirs("/sys/class/hwmon"):
        name = read(h + "/name")
        if name in ("k10temp", "zenpower"):
            return h + "/temp1_input"  # Tctl
        if name == "coretemp":
            for i in range(1, 8):
                if read(f"{h}/temp{i}_label").startswith("Package"):
                    return f"{h}/temp{i}_input"
            return h + "/temp1_input"
    for h in hwmon_dirs("/sys/class/hwmon"):
        if read(h + "/name") in ("cpu_thermal", "acpitz"):
            return h + "/temp1_input"
    return ""


def find_disk_temp():
    for h in hwmon_dirs("/sys/class/hwmon"):
        if read(h + "/name") in ("nvme", "drivetemp"):
            return h + "/temp1_input"
    return ""


def physical_disks():
    disks = []
    for name in sorted(os.listdir("/sys/block")):
        if os.path.exists(f"/sys/block/{name}/device") and not name.startswith(("zram", "loop", "sr")):
            disks.append(name)
    return disks


def mounts():
    """/ and /home when it's a separate file system."""
    out, seen = [], set()
    for path in ("/", "/home"):
        try:
            st = os.statvfs(path)
        except OSError:
            continue
        dev = (st.f_blocks, st.f_files)  # btrfs subvolumes have their own st_dev
        if dev not in seen:
            seen.add(dev)
            out.append(path)
    return out


# ---- per-tick readers ----------------------------------------------------------

def cpu_times():
    """[(busy, total)] for the whole CPU then each core, in jiffies."""
    out = []
    for line in read("/proc/stat").splitlines():
        if not line.startswith("cpu"):
            break
        v = [int(x) for x in line.split()[1:]]
        idle = v[3] + (v[4] if len(v) > 4 else 0)
        total = sum(v[:8])  # guest time is already in user
        out.append((total - idle, total))
    return out


def meminfo():
    m = {}
    for line in read("/proc/meminfo").splitlines():
        k, _, v = line.partition(":")
        m[k] = int(v.split()[0]) * 1024
    total = m.get("MemTotal", 0)
    avail = m.get("MemAvailable", 0)
    return {
        "total": total,
        "used": total - avail,
        "cache": m.get("Cached", 0) + m.get("SReclaimable", 0) + m.get("Buffers", 0) - m.get("Shmem", 0),
        "swapTotal": m.get("SwapTotal", 0),
        "swapUsed": m.get("SwapTotal", 0) - m.get("SwapFree", 0),
    }


def cpu_freq_mhz():
    freqs = []
    for i in range(NCPU):
        f = read_int(f"/sys/devices/system/cpu/cpu{i}/cpufreq/scaling_cur_freq")
        if f:
            freqs.append(f)
    return round(sum(freqs) / len(freqs) / 1000) if freqs else 0


def disk_bytes(disks):
    r = w = 0
    for line in read("/proc/diskstats").splitlines():
        f = line.split()
        if len(f) > 9 and f[2] in disks:
            r += int(f[5]) * 512
            w += int(f[9]) * 512
    return r, w


def net_bytes():
    """Received/sent bytes over the real network devices (not lo, VPNs, bridges)."""
    rx = tx = 0
    for line in read("/proc/net/dev").splitlines()[2:]:
        name, _, rest = line.partition(":")
        name = name.strip()
        if not os.path.exists(f"/sys/class/net/{name}/device"):
            continue
        f = rest.split()
        rx += int(f[0])
        tx += int(f[8])
    return rx, tx


def default_iface():
    best, metric = "", None
    for line in read("/proc/net/route").splitlines()[1:]:
        f = line.split()
        if len(f) > 6 and f[1] == "00000000" and (metric is None or int(f[6]) < metric):
            best, metric = f[0], int(f[6])
    return best


def temp_c(path):
    v = read_int(path) if path else 0
    return round(v / 1000) if v else None


# ---- processes and GPU clients -------------------------------------------------

class Procs:
    def __init__(self, gpus):
        self.prev = {}        # (pid, start) -> cpu jiffies
        self.names = {}       # (pid, start) -> name
        self.drm_fds = {}     # pid -> [fd numbers open on /dev/dri]
        self.fd_scan = 0      # ticks until the next full /dev/dri scan
        self.engines = {}     # (pdev, client id) -> {engine: ns}
        self.gpu_pdev = gpus[0]["pdev"] if gpus else ""

    def name(self, pid, comm):
        # comm is cut at 15 characters: take the program's name from its command then
        if len(comm) < 15:
            return comm
        argv0 = read(f"/proc/{pid}/cmdline").split("\0")[0]
        base = os.path.basename(argv0.split(" ")[0]).rstrip(":")  # some rewrite it: "name: waiting..."
        return base if base.startswith(comm) else comm

    def scan_drm_fds(self, pids):
        found = {}
        for pid in pids:
            fds = []
            try:
                for fd in os.listdir(f"/proc/{pid}/fd"):
                    try:
                        if os.readlink(f"/proc/{pid}/fd/{fd}").startswith("/dev/dri/"):
                            fds.append(fd)
                    except OSError:
                        pass
            except OSError:
                continue
            if fds:
                found[pid] = fds
        self.drm_fds = found

    def gpu_time(self, elapsed):
        """GPU use per pid (%) and for the main GPU as a whole (%), from fdinfo."""
        per_pid, seen, totals, capacity = {}, set(), {}, {}
        engines = {}
        for pid, fds in self.drm_fds.items():
            pid_busy = {}
            for fd in fds:
                info = {}
                for line in read(f"/proc/{pid}/fdinfo/{fd}").splitlines():
                    k, _, v = line.partition(":")
                    info[k] = v.strip()
                client = (info.get("drm-pdev", ""), info.get("drm-client-id"))
                if client[1] is None or client in seen:
                    continue  # the same client through another fd (or another process)
                seen.add(client)
                now = {}
                for k, v in info.items():
                    if k.startswith("drm-engine-capacity-"):
                        capacity[k[20:]] = max(1, int(v))
                    elif k.startswith("drm-engine-") and v.endswith(" ns"):
                        now[k[11:]] = int(v[:-3])
                engines[client] = now
                before = self.engines.get(client)
                if not before:
                    continue
                for eng, ns in now.items():
                    d = max(0, ns - before.get(eng, ns))
                    pid_busy[eng] = pid_busy.get(eng, 0) + d
                    if client[0] == self.gpu_pdev:
                        totals[eng] = totals.get(eng, 0) + d
            if pid_busy:
                per_pid[pid] = max(ns / capacity.get(e, 1) for e, ns in pid_busy.items()) / (elapsed * 1e9) * 100
        self.engines = engines
        busy = max((ns / capacity.get(e, 1) for e, ns in totals.items()), default=0) / (elapsed * 1e9) * 100
        return per_pid, min(100.0, busy)

    def sample(self, elapsed, want_list, want_gpu):
        pids = [p for p in os.listdir("/proc") if p.isdigit()]
        if want_gpu:
            self.fd_scan -= 1
            if self.fd_scan <= 0:
                self.scan_drm_fds(pids)
                self.fd_scan = 5
            gpu_pid, gpu_busy = self.gpu_time(elapsed)
        else:
            gpu_pid, gpu_busy = {}, None
        if not want_list:
            self.prev = {}  # stale by the time the list is back: start over then
            return None, gpu_busy

        out, prev, names = [], {}, {}
        scale = 100 / (elapsed * CLK * NCPU)  # share of the whole CPU, like the CPU %
        for pid in pids:
            stat = read(f"/proc/{pid}/stat")
            if not stat:
                continue
            comm = stat[stat.index("(") + 1:stat.rindex(")")]
            f = stat[stat.rindex(")") + 2:].split()
            if int(f[6]) & PF_KTHREAD:
                continue
            key = (pid, f[19])
            jiffies = int(f[11]) + int(f[12])
            prev[key] = jiffies
            names[key] = self.names.get(key) or self.name(pid, comm)
            cpu = (jiffies - self.prev[key]) * scale if key in self.prev else 0
            statm = read(f"/proc/{pid}/statm").split()
            mem = (int(statm[1]) - int(statm[2])) * PAGE if len(statm) > 2 else 0  # resident, not shared
            try:
                uid = os.stat(f"/proc/{pid}").st_uid
            except OSError:
                continue
            out.append([int(pid), names[key], round(cpu, 1), mem, round(gpu_pid.get(pid, 0), 1), uid])
        self.prev, self.names = prev, names
        return out, gpu_busy


# ---- main loop -----------------------------------------------------------------

def main():
    gpus = find_gpus()
    gpu = gpus[0] if gpus else None
    gpu_busy_file = gpu and os.path.exists(gpu["dev"] + "/gpu_busy_percent")
    cpu_temp_path = find_cpu_temp()
    disk_temp_path = find_disk_temp()
    disks = physical_disks()
    mount_list = mounts()

    def emit(obj):
        try:
            sys.stdout.write(json.dumps(obj, separators=(",", ":")) + "\n")
            sys.stdout.flush()
        except BrokenPipeError:  # the shell has gone
            os.dup2(os.open(os.devnull, os.O_WRONLY), 1)
            sys.exit(0)

    emit({"info": {
        "cpu": cpu_model(),
        "cores": NCPU,
        "gpu": gpu["name"] if gpu else "",
        "uid": UID,
    }})

    procs = Procs(gpus)
    want_procs = False
    stdin_open = True
    buf = b""

    last_t = time.monotonic()
    last_cpu = cpu_times()
    last_disk = disk_bytes(disks)
    last_net = net_bytes()
    procs.sample(1, want_procs, gpu is not None and not gpu_busy_file)  # first reading for the deltas
    next_t = last_t + 1

    while True:
        # Wait for the next tick, reading "procs on/off" meanwhile
        while True:
            timeout = next_t - time.monotonic()
            if timeout <= 0:
                break
            ready, _, _ = select.select([0] if stdin_open else [], [], [], timeout)
            if not ready:
                if not stdin_open:
                    time.sleep(max(0, next_t - time.monotonic()))
                continue
            chunk = os.read(0, 4096)
            if not chunk:
                stdin_open = False
                continue
            buf += chunk
            while b"\n" in buf:
                line, buf = buf.split(b"\n", 1)
                cmd = line.decode(errors="replace").strip()
                if cmd in ("procs on", "procs off"):
                    want_procs = cmd == "procs on"
        next_t += 1
        if next_t < time.monotonic():  # suspended, or very late: don't catch up
            next_t = time.monotonic() + 1

        now = time.monotonic()
        elapsed = max(0.05, now - last_t)
        last_t = now

        cpu = cpu_times()
        usage = []
        for (b1, t1), (b0, t0) in zip(cpu, last_cpu):
            usage.append(round((b1 - b0) / (t1 - t0) * 100, 1) if t1 > t0 else 0)
        last_cpu = cpu

        disk = disk_bytes(disks)
        net = net_bytes()
        rates = [max(0, (a - b) / elapsed) for a, b in zip(disk + net, last_disk + last_net)]
        last_disk, last_net = disk, net

        proc_list, fd_busy = procs.sample(elapsed, want_procs, gpu is not None and (want_procs or not gpu_busy_file))

        sample = {
            "cpu": {
                "usage": usage[0] if usage else 0,
                "cores": usage[1:],
                "mhz": cpu_freq_mhz(),
                "temp": temp_c(cpu_temp_path),
            },
            "mem": meminfo(),
            "disk": {
                "read": round(rates[0]),
                "write": round(rates[1]),
                "temp": temp_c(disk_temp_path),
                "mounts": [],
            },
            "net": {
                "down": round(rates[2]),
                "up": round(rates[3]),
                "iface": default_iface(),
            },
            "uptime": int(float(read("/proc/uptime", "0").split()[0])),
        }
        iface = sample["net"]["iface"]
        sample["net"]["wifi"] = bool(iface) and os.path.exists(f"/sys/class/net/{iface}/wireless")
        for path in mount_list:
            try:
                st = os.statvfs(path)
                total = st.f_blocks * st.f_frsize
                sample["disk"]["mounts"].append({"path": path, "total": total, "used": total - st.f_bfree * st.f_frsize})
            except OSError:
                pass
        if gpu:
            hw = gpu["hwmon"]
            power = read_int(hw + "/power1_average") or read_int(hw + "/power1_input") if hw else 0
            mhz = read_int(hw + "/freq1_input") // 1_000_000 if hw else 0
            if not mhz:
                mhz = read_int(gpu["card"] + "/gt_act_freq_mhz")
            sample["gpu"] = {
                "usage": read_int(gpu["dev"] + "/gpu_busy_percent") if gpu_busy_file else round(fd_busy or 0, 1),
                "vramUsed": read_int(gpu["dev"] + "/mem_info_vram_used"),
                "vramTotal": gpu["vram"],
                "temp": temp_c(hw + "/temp1_input") if hw else None,
                "watts": round(power / 1e6) if power else None,
                "mhz": mhz or None,
            }
        if proc_list is not None:
            sample["procs"] = proc_list
        emit(sample)


if __name__ == "__main__":
    try:
        main()
    except KeyboardInterrupt:
        pass
