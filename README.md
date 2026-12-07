# kaku-hypr

A Fedora [Hyprland](https://hyprland.org) desktop built with
[Quickshell](https://quickshell.org): Tokyo Night colors and square corners everywhere (*kaku*, 角, is Japanese for "square / corner").

![Lock screen: the squares line up as you type, sulk at a wrong password, and rush away on unlock](screenshots/lock.gif)

## What's in it

Everything below is QML in [`config/quickshell/`](config/quickshell), written for this
setup:

- **Bar**: workspaces, clock, tray, Bluetooth, network, battery, sound, display, night
  light, caffeine (no sleep, still on after a restart), screen recording timer, pending
  updates, Claude, ChatGPT and OpenCode Go plan usage (if Claude Code / Codex /
  opencode is signed in), ntfy messages (if set up).
- **Panels** that drop down from the bar: sound (devices, per-app volume, what's
  playing), network (Wi-Fi, connection details, live traffic), Bluetooth, display
  (text size; per screen: on/off, main screen, brightness, monitors included over
  DDC/CI, HDR, scale; all still set after a restart),
  battery (health, power modes), calendar, system monitor (see below), AI usage limits and when they reset,
  [ntfy](https://ntfy.sh) messages (see below).
- **Launcher** (Super+Space): apps, plus menus for screenshots and recording, tools
  (night light, keyboard shortcuts, calculator, clipboard history), installing and
  removing Fedora packages and Flathub apps, updates, default apps, power.
- **Emoji picker**: a small window with emoji only, in a grid. Type to search by
  name (English), then Enter or click one: it's typed where the cursor is and
  copied to the clipboard. It opens with Super+; — on AZERTY that's the key with
  the `.` legend, no Shift needed.
- **Notifications**, **volume / brightness / keyboard layout indicators**.
- **Lock screen** where little square spirits drift around, line up as you type your
  password, hold their breath while it's checked, and sulk when it's wrong. Password or
  fingerprint.
- **Admin password prompt** (polkit agent) in the same style.
- **Login screen** (SDDM theme) matching the lock screen.
- **Speech to text** (optional) with [voxtype](https://github.com/peteonrails/voxtype):
  hold Super+D, speak, let go, and the text is typed where the cursor is (the language
  is detected). Runs offline (NVIDIA Parakeet); your voice level shows on screen.
- **DNS over HTTPS**: every lookup is encrypted to Mullvad (`dns.mullvad.net`),
  while `*.ts.net` names still go to Tailscale. The network panel's DNS buttons
  switch to Cloudflare (`cloudflare-dns.com`), e.g. when Mullvad is down, or turn
  it off (the network's own DNS, usually the router). One provider at a time.
- Low battery warnings, automatic night light (sunset to sunrise), clipboard history,
  the wallpaper.

![Login screen](screenshots/login.gif)

| | |
| --- | --- |
| ![Desktop](screenshots/desktop.png) | ![Launcher](screenshots/launcher.png) |
| ![Sound panel](screenshots/panel-volume.png) | ![Notification](screenshots/notification.png) |
| ![Display panel](screenshots/panel-display.png) | ![Battery panel](screenshots/panel-battery.png) |
| ![Calendar](screenshots/panel-calendar.png) | ![Volume indicator](screenshots/osd.png) |

## Install

On Fedora 45:

    git clone https://github.com/mickeiik/kaku-hypr
    cd kaku-hypr
    ./install.sh

It adds the [lionheartp/Hyprland](https://copr.fedorainfracloud.org/coprs/lionheartp/Hyprland/)
COPR (Hyprland isn't in Fedora's own repos), installs the packages in
[`packages.txt`](packages.txt), copies the config files
into place (your existing ones are moved to `~/.config/kaku-backup-<date>` first), sets
up the login screen, enables fingerprint login and lockout after 3 wrong passwords
(faillock), and sets the GTK theme. Log out, then pick Hyprland on the login screen:
click the session name under the password (or press F10). The login screen remembers it.
The login screen itself runs on Sway (Fedora's `sddm-wayland-sway`), which also lists a
plain Sway session there.

It first asks whether to add speech to text (or pass `--dictation` / `--no-dictation`).
That's voxtype, from its GitHub releases (it isn't in Fedora's), and its ~0.74 GB speech
model, loaded only while you dictate. Its updates then come with the rest, in the
launcher's Update.

The keyboard is French AZERTY: change
`kb_layout` in `config/hypr/conf.d/10-input.lua` for yours. Dates are in French
(`locale` in `config/quickshell/Theme.qml`).

**System monitor** (Ctrl+Shift+Esc, or System monitor in the launcher's Tools): live
CPU (and each core), memory, GPU, disk and network use with a graph of the last minute,
temperatures, and the processes using the most, sorted by CPU, memory or GPU (click a
column). Your own processes can be ended: ✕, then click again to confirm; one still
running 3 s later can be forced. The gear chooses what the bar shows (CPU, memory, GPU,
CPU temperature, network speed; none = a chip icon that turns yellow or red when busy),
the top 8 processes or all of them, and one line per app. Turning "Show on the bar" off hides
the button and stops all reading while the panel is closed (no CPU used then). GPU use comes from the
driver on AMD and from each app's GPU time on Intel. Settings are in
`~/.config/kaku/system.json`.

**AI usage**: the bar shows the subscriptions whose command-line tool is signed in
(Claude Code, Codex, opencode). The gear in the panel chooses which of Claude,
ChatGPT and OpenCode Go appear; a hidden one isn't checked at all, so no usage
request is made for it. The choice is in `~/.config/kaku/ai-usage.json`. Tools >
AI usage in the launcher opens the panel even if every subscription is hidden.

**ntfy**: Tools > ntfy notifications in the launcher puts a bell on the bar, and its
panel lists the messages of your topics (the last 7 days that the server keeps); long
ones open on a click, and you can clear one (its ×) or all of them from the list. The
gear in the panel sets the server, your account and the topics, with the priority from
which each topic's messages also pop up (urgent ones stay until closed). Signing in
with your username and password gets this PC its own access token, and the password
isn't kept (you can paste a token instead). Sign out deletes the token, on the server
too. Attachments open in their default app, or in the browser; links and "Open in
ntfy" in the browser. The server and topics are in `~/.config/kaku/ntfy.json`, the
token in `~/.config/kaku/ntfy-token` (readable by you only; keep it out of your
dotfiles).

**Screens**: the display panel saves what you set (on/off, scale, HDR, main screen) in
`~/.config/hypr/conf.d/20-monitors.lua`, one `hl.monitor({...})` line per screen. To
place screens or rotate one, edit their line there (position and rotation are kept when
the panel changes the rest). HDR is offered for screens that take HDR10 (`bitdepth = 10,
cm = "hdr"`). Chromium-based apps look washed out in HDR unless started with
`--disable-features=WaylandWpColorManagerV1`; `install.sh` sets it for Brave and
VSCodium (Flathub). Other Chromium/Electron apps need the same flag, each in its own way.

## Keys

| Keys | |
| --- | --- |
| Super+Space | launcher |
| Super+Return | terminal (foot) |
| Super+Shift+B / Super+Alt+B | browser / private window |
| Super+W | close window |
| Super+F | fullscreen |
| Super+Shift+Space | floating on/off |
| Super+R | resize mode (arrows, Enter to finish) |
| Super+E | toggle split direction |
| Super+S / Super+Shift+S | scratchpad: show / send window there |
| Super+1…0 / Super+Shift+1…0 | workspace / move window there (AZERTY keys work) |
| Super+C / Super+V | copy / paste in any app, terminals included |
| Ctrl+Super+V | clipboard history |
| Super+; (the key with "." on AZERTY) | emoji picker: type to search, Enter types it here and copies it |
| Super+D (hold) | dictate, if installed: speak, let go to type it (Esc cancels) |
| Print / Alt+Print / Ctrl+Print | screenshot: area / window / screen |
| Super+Shift+E | power menu (log out, restart...) |
| Ctrl+Shift+Esc | system monitor (CPU, memory, GPU, processes) |

Windows tile automatically: each new one splits the focused window along its longer side
(Hyprland's dwindle layout). The launcher's Keyboard shortcuts list shows them all.

## Layout

| Path | |
| --- | --- |
| `config/hypr/` | Hyprland config, in Lua (Hyprland 0.57+): `hyprland.lua`, then `conf.d/*.lua` in name order |
| `config/quickshell/` | the shell (`shell.qml` is the entry point) |
| `config/swayidle/` | lock and screen off when idle |
| `config/sddm-theme/` | login screen |
| `config/voxtype/` | speech to text (model, language) |
| `config/gtk-3.0`, `gtk-4.0`, `foot`, `micro`, `swappy` | app theming |
| `config/dns/` | system-wide DNS over HTTPS to Mullvad or Cloudflare (dnscrypt-proxy behind systemd-resolved); `kaku-dns` switches |
| `config/systemd/` | runs voxtype's Parakeet build; starts dnscrypt-proxy after the network |
| `bin/` | `lock-screen` (Quickshell lock with swaylock fallback), `screenshot` (grim + slurp), `launcher-pkg` (package browsers, voxtype updates), `voxtype-onnx` (voxtype's Parakeet build) |

## License

[MIT](LICENSE)
