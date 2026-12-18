# Omarchy dotfiles

Theme-matched widgets for the current **Omarchy Quickshell bar**:

- **Prayer times:** automatic city detection by public IP, Hanafi Asr, and a click-open timetable showing five prayers plus sunrise.
- **CPU and RAM:** icons with live percentages and click-open quick-info panels. CPU shows per-core usage, clock, temperature, load, active power profile, and uptime; memory shows used, available, cached, shared, and swap memory. The CPU footer labels the kernel governor separately; Intel's dynamic `powersave` governor can coexist with the Performance power profile.
- **Notifications:** a bell opening recent history with a Do Not Disturb toggle.

Power profiles stay in the existing battery panel. An installed Slack status widget hides when empty.

CPU and RAM panels show their top three consumers, grouped by process name. CPU is measured between samples (100% is one full core); RAM uses RSS, which includes shared pages and can overcount shared memory. The RAM panel also shows memory pressure: the percentage of time some or all active tasks waited for memory over the last 10 seconds. Scroll or use arrow keys to reach additional details.

## Install

Run in your Omarchy desktop session, **without sudo**:

```bash
sudo pacman -S --needed git jq curl
git clone https://github.com/abd-farooqi/dotfiles.git ~/dotfiles
cd ~/dotfiles
./setup.sh
```

Already cloned? Run `git pull --ff-only && ./setup.sh` from the repo.

The installer copies only these three plugins, merges their entries into your existing bar, backs up replaced files under `~/.local/state/dotfiles-backups/`, and restarts the shell. It preserves your theme, other widgets, shortcuts, and settings. Re-running it updates the widgets without duplicates. It does not install the other personal dotfiles in this repository.

## Use

| Widget | Action |
|---|---|
| Next prayer | Click for the full timetable; use Refresh to detect location again |
| CPU / memory icon | Click for quick info; Tab switches between panels |
| Bell | Click for history; toggle Do Not Disturb inside |
| Battery | Existing power-profile controls |

Prayer location is checked every 15 minutes using [IPWhois](https://ipwhois.io/documentation); timings come from [AlAdhan](https://aladhan.com/prayer-times-api) using the Karachi method and Hanafi Asr. IP location is approximate and follows your VPN exit location. These are calculated prayer start times, not mosque jamaat times. Internet is required to load prayer times; network failures show a retry message.

CPU/RAM update every second. CPU power preference reads the hardware's energy/performance preference. Thermal throttling reports increases in kernel event/time counters since the previous sample, rather than an instantaneous throttle flag; unsupported hardware shows Unavailable. Only the selected CPU or RAM icon is underlined while its panel is open. Unavailable CPU sensors are marked as such. RAM usage treats reclaimable cache as available. Notifications use Omarchy's existing local history with faster wheel/touchpad scrolling; only notifications received by its daemon are available.

## Options and troubleshooting

```bash
./setup.sh --dry-run       # Validate without changing files
./setup.sh --no-restart    # Install, restart later
omarchy restart shell     # Reload widgets after changes
bash tests/setup.sh       # Test installation in temporary homes
node tests/models.cjs     # Optional: calculation tests (requires Node.js)
```

Requires the current Omarchy Quickshell shell with `qs.Ui.KeyboardPanel` and its bundled Nerd Font. Legacy Waybar installations are not supported by this installer. Prayer dates and next-prayer selection use the detected city's timezone.

If prayer times do not load, check access to `ipwho.is` and `api.aladhan.com`, then click Refresh. If icons look like boxes, restore your Omarchy Nerd Font.

Backups contain the previous `shell.json` and any replaced plugin directories. Restore the desired backup files into `~/.config/omarchy/`, then run `omarchy restart shell`.

Widget sources live in `.config/omarchy/plugins/abdullah.{prayer-times,system-usage,desktop-status}/`. The installer copies them, so later local changes are not automatically committed to this repo. Older application dotfiles and Waybar helper scripts remain available for manual use.

## Urdu and Pashto keyboard

Phonetic Urdu and Pashto layouts: each letter sits on the English key that sounds like it, and both languages share the same positions. Shift gives a related letter (Pashto letters such as ښ ږ ځ څ ټ ډ ړ ڼ live there), and AltGr (right Alt) gives rarer Arabic letters, vowel marks (AltGr+A/I/U = zabar/zer/pesh), and Urdu/Pashto digits. AltGr+Space types a zero-width non-joiner.

While Urdu or Pashto is active, a key map appears at the bottom of the screen as you type. It lights up each key you press, shows the Shift or AltGr letters while those are held, and hides after 3 seconds without typing.

```bash
./setup-keyboard.sh --dry-run   # Show what would change
./setup-keyboard.sh             # Install layouts and overlay, set Hyprland layouts to us,phonetic,phonetic
bash tests/keyboard.sh          # Check key positions and the installer in a temporary home
```

The overlay reads key presses from `/dev/input`, so your user needs the `input` group (`sudo usermod -aG input $USER`, then log out and back in). Any program you run can then read keyboard input. The overlay keeps key codes in memory only and passes just the keys on its map to the shell.

To change a key, edit `.config/omarchy/plugins/abdullah.keyboard-overlay/layouts.json` (each key is `[plain, Shift, AltGr]`), run `tools/gen-xkb.py`, then `./setup-keyboard.sh`. The xkb file in `.config/xkb/symbols/phonetic` is generated; do not edit it by hand.

## Automatic Wayland autocorrect (`waycorrect`)

Real-time typo correction on Space and punctuation for Hyprland/Wayland, paired with an Omarchy bar toggle (`󰓆` beside the keyboard layout):

- Uses curated SCOWL (`en_US-large`) + `cspell-dicts` validation lists (~136k valid English, slang, names, brands, and dev/CLI words) to avoid false positives, ~85k vetted typo pairs (`crate-ci/typos` + Wikipedia), and SymSpell's 82k frequency dictionary as a fallback.
- Only runs when the active layout is English (US) and skips password managers, paths, flags, URLs, and code identifiers.
- Click the `󰓆` bar button (or run `waycorrect toggle` / `waycorrect on` / `waycorrect off` / `waycorrect status`) to pause or resume instantly.
- Press `BackSpace` right after an autocorrection to revert to your original word and automatically add it to `~/.config/waycorrect/ignore.txt` so it won't be corrected again.
- Run `waycorrect ignore <word>` to manually add any word to `~/.config/waycorrect/ignore.txt` (live-reloaded).

```bash
./setup-waycorrect.sh --dry-run   # Show what would change
./setup-waycorrect.sh             # Install daemon, curated dictionaries, systemd user service, and bar toggle
```

## Wi-Fi hotspot widget

A hotspot icon next to Wi-Fi in the bar, with the number of connected devices. Click it for a panel to turn the hotspot on or off, change its name and password, copy the password, and see connected devices (name, IP, signal, time connected). Right click toggles it directly.

It uses `create_ap` to share your current Wi-Fi (or ethernet) connection, so it works even while you're on Wi-Fi when the card supports AP mode alongside a normal connection (most Intel cards do, on the same channel).

```bash
paru -S linux-wifi-hotspot
./setup-hotspot.sh
```

Settings live in `~/.config/hotspot/hotspot.conf` (mode 600, never committed). The QR button in the popup (or `omarchy-shell hotspot.qr show`) shows a code phones scan to join, and Control Center gets a Personal Hotspot pill. `setup-hotspot.sh` also installs a root-owned helper plus a polkit rule so turning it on/off and saving don't ask for a password, and `hotspot-restore.service` turns it back on at login if it was left on. From a terminal: `hotspot-ctl on|off|toggle|restart`, `hotspot-ctl set <name> <password>`, and `hotspot-status` for JSON state. 

## macOS Tahoe look (Noman's omarchy-macos, keeping these widgets)

`omarchy-macos/install.sh` installs the latest [NomanBinBasheer/omarchy-macos](https://github.com/NomanBinBasheer/omarchy-macos) (top bar, Control Center, Spotlight, Dock, notifications) while keeping the widgets in this repo, and keeps Omarchy's tiling:

```bash
./omarchy-macos/install.sh --light      # add --skip-icons to skip the MacTahoe icon theme
```

What it does on top of the stock installer:

- Never installs the repo's bundled `abdullah.*` plugins over yours, keeps your Agents and battery widgets, and puts back every widget the installer drops (keyboard layout, waycorrect, hotspot right after Wi-Fi…).
- Keeps tiling: no titlebars, traffic-light/minimize buttons, Ctrl+Alt snapping, maximized→floating conversion or Alt+Tab/Super+arrow rebinds. Super+M (minimize to a hidden dock) is unbound, and the Window menu drops Minimize/Zoom/Tile. `restore-windows.py` brings back any window those tools hid or floated.
- Turns on Noman's macOS launcher for Super+Space and the other menu keys (his installer forgot to list it), fixes a missing import in the notifications plugin, and points "Open Files" at `omarchy launch files`.
- Closer to real Tahoe: transparent 24pt bar, SF Pro Text, smoky grey glass with a gradient rim and blur behind every shell popup, highlight only while a menu is open, animations on. `--light` uses blur size 7 / 3 passes and no window shadows.
- Weather shows the temperature (`abdullah.macos-weather`, generated from Noman's widget at install time).
- Prayer times use Noman's design with the offline engine from `abdullah.prayer-times` (`calendar.py`): saved city, monthly timetable cached, works without internet. Change the city with `python3 ~/.config/omarchy/plugins/nomanbinbasheer.prayer-times/calendar.py --city Lahore --country Pakistan` (or `--detect`).
- Control Center gets a Personal Hotspot pill when the hotspot widget is installed.
- One Wi-Fi icon: `abdullah.network`, a copy of Omarchy's network widget with the macOS SF Wi-Fi symbol and the glass finish, replaces Noman's Wi-Fi menu. It keeps everything: QR sharing, speed test, connection details, DNS, known networks, captive portal. Control Center's Wi-Fi page also gets Share Network and Speed Test (`wifi-tools.py`), and its **Wi-Fi Settings…** opens this same panel.
- Windows stay square through a window rule while the shell's controls keep Noman's 14px rounding.
- CPU/RAM and prayer times use Noman's Liquid Glass restyles of these widgets (`nomanbinbasheer.system-usage`, `nomanbinbasheer.prayer-times`, generated by `noman-widgets.py`), with a live CPU graph in the menu bar and a live 60-second usage graph in the popup. The original `abdullah.*` versions stay in this repo.
- Backs up `shell.json`, `shell.toml`, all plugins and `hypr/*.lua` first and prints a one-line undo.

The `abdullah.*` widgets use three small shared files copied into each plugin: `MacBarButton.qml` (SF Symbol menu bar item), `MacGlass.qml` (rounder corners, sheen and shadow on a popup card) and `MacSectionHeader.qml` (sentence-case section headings).

## Workspace switch animations (`ws-anim`)

Nine switchable workspace animations: Noman's spring slide, rubber band, elevator, ghost drift, warp jump, distance-aware (slide next door, warp far), workspace personalities (1 slide, 2 elevator, 3 ghost, 4 rubber), chaos (random each switch) and prayer moods (calm fade from Maghrib to Fajr, rubber band by day, from the offline prayer-times cache).

**Super+Alt+W** cycles (Shift goes back) and a notification names the mode; `ws-anim list|next|prev|<mode>` does the same from a terminal. The choice is kept in `~/.local/state/ws-anim`.

Install: copy `.config/hypr/workspace-anim.lua` to `~/.config/hypr/`, `.local/bin/ws-anim` to `~/.local/bin/`, and add `require("hypr.workspace-anim")` at the end of `~/.config/hypr/hyprland.lua`. It wraps the workspace keys (Super+1..0, Super+Tab, Super+Shift+Tab, Super+Alt+Left/Right) so dynamic modes can pick the animation before each switch.
