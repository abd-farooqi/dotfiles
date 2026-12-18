#!/usr/bin/env bash
# Install Noman's omarchy-macos (latest) while keeping Abdullah's own widgets.
#
#   ./omarchy-macos/install.sh [--light] [--dry-run] [--no-restart]
#
# What it does differently from the stock ./install.sh:
#   - Pulls the latest omarchy-macos first.
#   - Never installs the repo's bundled abdullah.* plugins (old copies of ours),
#     so the live ones in ~/.config/omarchy/plugins stay exactly as they are.
#   - Keeps our Agents widget (with its settings) instead of adding a second one.
#   - Keeps our power widget instead of adding a second battery icon.
#   - Puts back every widget the installer drops (keyboard layout, waycorrect,
#     weather, superwhisper...) and keeps the hotspot right after Wi-Fi.
#   - Skips the Super+Shift+F rebinds, which call a `tahoe-finder` that
#     doesn't exist here (the file manager shortcut would stop working).
#   - --light: blur size 7 / 3 passes (Noman uses 11 / 3), no window shadows.
#   - Backs up all of ~/.config/omarchy plugins + configs and hypr/*.lua to one tarball.
set -euo pipefail

REPO="${OMARCHY_MACOS_REPO:-$HOME/workspaces/omarchy-macos}"
REMOTE="https://github.com/NomanBinBasheer/omarchy-macos.git"
CFG="${XDG_CONFIG_HOME:-$HOME/.config}"
light=false; dry_run=false; restart=true; extra=()

for arg in "$@"; do
  case "$arg" in
    --light) light=true ;;
    --dry-run) dry_run=true ;;
    --no-restart) restart=false ;;
    --skip-icons) extra+=(--skip-icons) ;;
    -h|--help) sed -n 2,19p "$0"; exit 0 ;;
    *) echo "Unknown option: $arg" >&2; exit 1 ;;
  esac
done

# 1. Latest omarchy-macos
if [[ -d "$REPO/.git" ]]; then
  git -C "$REPO" pull -q --ff-only
else
  git clone -q "$REMOTE" "$REPO"
fi
echo "omarchy-macos at $(git -C "$REPO" log -1 --format='%h %cs %s')"

# 2. Staging copy without the bundled abdullah.* plugins
stage="$(mktemp -d)"
trap 'rm -rf "$stage"' EXIT
rsync -a --exclude=.git --exclude='plugins/abdullah.*' "$REPO/" "$stage/"
# Noman's Liquid Glass restyles of the CPU/RAM and prayer-times widgets, under
# his own plugin ids, with a live CPU graph added (see the helper).
python3 "$(dirname -- "$(readlink -f -- "$0")")/noman-widgets.py" "$REPO/plugins" "$stage/plugins"
# Keep Omarchy's "Share with QR code" and "Speed test" in the macOS Wi-Fi menus.
python3 "$(dirname -- "$(readlink -f -- "$0")")/wifi-tools.py" "$stage/plugins"

# Keep Omarchy's tiling behaviour: no macOS keybindings (Ctrl+Alt snapping floats
# windows; Alt+Tab / Super+arrows / Super+Shift+F rebinds), no titlebars, no
# traffic-light/minimize buttons, no maximized->floating conversion. Only the look
# (blur, rounding, animations, layer blur) is kept.
empty_block=$'-- BEGIN omarchy-macos\n-- (macOS keybindings and titlebar overrides disabled; Omarchy defaults kept)\n-- END omarchy-macos'
printf '%s\n' "$empty_block" > "$stage/hypr/macos-bindings.lua"
printf '%s\n' "$empty_block" > "$stage/hypr/macos-looknfeel.lua"
python3 - "$stage/hypr/macos-blur.lua" <<'PY'
import re, sys
p = sys.argv[1]; s = open(p).read()
# Drop the hyprbars titlebar section (from its comment to the first layer rule).
a = s.index("-- Authentic macOS 26 Tahoe frosted titlebars")
b = s.index("hl.layer_rule(", a)
s = s[:a] + s[b:]
# Drop the floating-workspace / maximized->floating handlers after the layer rules.
c = s.index("-- Keep floating macOS workspaces")
s = s[:c] + "-- END omarchy-macos\n"
# Windows stay square (Abdullah prefers sharp corners), but the global rounding
# stays at Noman's 14px: the shell takes its control radius (text fields,
# buttons, Omarchy menus) from it, and at 0 those turned square inside the
# rounded glass popups. A rule squares the windows themselves.
s = s.replace("-- END omarchy-macos", """-- Square windows; rounded shell controls (they follow decoration.rounding).
hl.window_rule({ match = { class = ".*" }, rounding = 0 })
-- END omarchy-macos""", 1)
# The macos_snap helper is no longer used.
s = re.sub(r'^local macos_snap = .*\n', '', s, flags=re.M)
open(p, 'w').write(s)
PY
# Frosted glass behind Omarchy's own popups (the shell's flyouts, menus, OSD),
# without turning on Omarchy's "glassy windows" toggle, which fades every window.
python3 - "$stage/hypr/macos-blur.lua" <<'PY'
import sys
p = sys.argv[1]; s = open(p).read()
rule = '''hl.layer_rule({
  match = { namespace = "^(omarchy-keyboard-panel|omarchy-menu|omarchy-osd|omarchy-polkit|omarchy-clipboard|omarchy-emojis)$" },
  blur = true,
  ignore_alpha = 0.12,
})

'''
s = s.replace("-- END omarchy-macos", rule + "-- END omarchy-macos", 1)
open(p, 'w').write(s)
PY
# Closer to real macOS Tahoe (see the gap notes): Apple's SF Pro font, smoky
# grey glass instead of a navy tint, and menu bar items that highlight only
# while their menu is open (no hover highlight).
python3 - "$stage/plugins" <<'PY'
import pathlib, re, sys
def grey(m):
    r, g, b, a = (float(x) for x in m.groups())
    if max(r, g, b) <= 0.35 and b - r >= 0.03:
        v = round((r + g + b) / 3 * 1.05 + 0.04, 2)
        return f"Qt.rgba({v:.2f}, {v:.2f}, {min(1, v + 0.01):.2f}, {a})"
    return m.group(0)
rgba = re.compile(r'Qt\.rgba\(([\d.]+), ([\d.]+), ([\d.]+), ([\d.]+)\)')
for f in pathlib.Path(sys.argv[1]).glob("nomanbinbasheer.*/*.qml"):
    s = f.read_text()
    s = s.replace('"Adwaita Sans"', '"SF Pro Text"')
    s = rgba.sub(grey, s)
    out = []
    for line in s.split("\n"):
        if "containsMouse" in line and re.search(r'[pP]illHover', line) and "color:" in line:
            line = re.sub(r'\s*\|\|\s*\w+\.containsMouse', '', line)
            line = re.sub(r'\(\w+\.containsMouse \? root\.\w*[pP]illHover : "transparent"\)', '"transparent"', line)
        out.append(line)
    f.write_text("\n".join(out))
PY
# "Open Files" in the active-app menu calls tahoe-finder, which isn't installed.
sed -i 's/cmd: "tahoe-finder"/cmd: "omarchy launch files"/' "$stage/plugins/nomanbinbasheer.macos-active-app/BarWidget.qml"
# App and Window menus: drop Minimize / Zoom / Center / Tile items (they float or
# hide windows), and show Omarchy's real shortcuts instead of fake ⌘ ones.
python3 - "$stage/plugins/nomanbinbasheer.macos-active-app/BarWidget.qml" <<'PY'
import re, sys
p = sys.argv[1]; s = open(p).read()
s = re.sub(r'^\s*\{ kind: "item", label: strings\.t\("(minimize|zoomWindow|centerWindow|tileLeft|tileRight|tilePair)"\).*\n', '', s, flags=re.M)
# A separator left at the top of a list, or right after another one, goes too.
out = []
for line in s.split("\n"):
    if line.strip() == '{ kind: "sep" },' and out and (out[-1].strip() == "return [" or out[-1].strip() == '{ kind: "sep" },'):
        continue
    out.append(line)
s = "\n".join(out)
real = {
    "fullscreen": "Super F", "quitApp": "Super W", "closeWindow": "Super W",
    "newTerminal": "Super ⏎", "newBrowser": "Super ⇧ B", "openFiles": "Super ⇧ F",
    "screenshot": "Print", "clipboard": "Super ⌃ V", "toggleFloat": "Super T", "cycleLayout": "",
}
def fix(m):
    key = m.group(1)
    return m.group(0).replace(m.group(2), 'shortcut: "%s"' % real.get(key, ""))
s = re.sub(r'label: strings\.t\("(\w+)"\)(?:\.arg\([^)]*\))?, (shortcut: "[^"]*")', fix, s)
open(p, 'w').write(s)
PY
# The traffic-light / minimize overlay service is not installed.
rm -rf "$stage/plugins/nomanbinbasheer.macos-inline-lights"
# Upstream bug: notifications Service.qml uses Commons.* without importing it as Commons.
svc="$stage/plugins/nomanbinbasheer.notifications/Service.qml"
if [[ -f "$svc" ]] && ! grep -q '^import qs.Commons as Commons' "$svc"; then
  sed -i 's/^import qs.Commons$/import qs.Commons\nimport qs.Commons as Commons/' "$svc"
fi
if $light; then
  python3 - "$stage/hypr/macos-blur.lua" <<'PY'
import re, sys
p = sys.argv[1]; s = open(p).read()
s = re.sub(r'(shadow = \{\s*enabled = )true', r'\1false', s)
s = re.sub(r'size = 11,', 'size = 7,', s)
# keep 3 passes: fewer looks smeared rather than frosted
open(p, 'w').write(s)
PY
fi

if $dry_run; then
  echo "Dry run: would install from $stage (abdullah.* plugins excluded$($light && echo ', light blur'))."
  ls "$stage/plugins"
  exit 0
fi

# 3. Full backup
backup_dir="$HOME/.local/state/dotfiles-backups"
mkdir -p "$backup_dir"
backup="$backup_dir/pre-omarchy-macos-$(date +%Y%m%d-%H%M%S).tar.gz"
tar -czf "$backup" -C "$CFG" omarchy/shell.json omarchy/shell.toml omarchy/plugins \
  $(cd "$CFG" && ls hypr/*.lua 2>/dev/null) 2>/dev/null || true
echo "Backup: $backup"
cp "$CFG/omarchy/shell.json" "$stage/shell.before.json"

# 4. Stock installer from the staging copy (no agents: we keep ours)
"$stage/install.sh" --no-agents --no-restart "${extra[@]}"

# 5. Put our widgets back
python3 - "$CFG/omarchy/shell.json" "$stage/shell.before.json" <<'PY'
import json, sys
path, before_path = sys.argv[1], sys.argv[2]
data = json.load(open(path)); before = json.load(open(before_path))
layout = data["bar"]["layout"]; old = before.get("bar", {}).get("layout", {})
right = layout["right"]

def ids(items): return [i.get("id") for i in items if isinstance(i, dict)]
def old_entry(wid):
    for sec in old.values():
        for item in sec:
            if isinstance(item, dict) and item.get("id") == wid: return dict(item)
    return {"id": wid}

# One Agents widget (ours) and one battery (ours); no update icon.
right[:] = [i for i in right if i.get("id") not in ("omarchy.agents", "omarchy.system-update")]
if "abdullah.power" in ids(right):
    right[:] = [i for i in right if i.get("id") != "nomanbinbasheer.macos-battery"]

# Widgets stock install replaced on purpose with macOS versions.
replaced = {"omarchy.menu", "omarchy.workspaces", "omarchy.spacer", "omarchy.clock", "omarchy.network",
            "omarchy.bluetooth", "omarchy.audio", "omarchy.monitor", "omarchy.battery", "omarchy.agents"}
upgrades = {"omarchy.weather": "nomanbinbasheer.macos-weather"}

present = set(ids(right)) | {i for s in layout.values() for i in ids(s)}
wifi_at = ids(right).index("nomanbinbasheer.macos-wifi")
for sec in ("left", "centerBegin", "center", "centerEnd", "right"):
    for item in old.get(sec, []):
        wid = item.get("id") if isinstance(item, dict) else None
        if not wid or wid in replaced or wid in present: continue
        entry = dict(item)
        if wid in upgrades:
            if upgrades[wid] in present: continue
            entry["id"] = upgrades[wid]
        right.insert(wifi_at, entry); wifi_at += 1; present.add(entry["id"])

# Hotspot sits right after Wi-Fi.
if "abdullah.hotspot" in ids(right):
    hs = right.pop(ids(right).index("abdullah.hotspot"))
    right.insert(ids(right).index("nomanbinbasheer.macos-wifi") + 1, hs)

# Tahoe's menu bar is transparent (the installer makes it glassy).
data["bar"]["background"] = "none"

# Noman's macOS launcher answers Super+Space, the other menu keys and the Apple
# menu items. Omarchy only enables a third-party plugin that shell.json lists,
# and his installer didn't list it (fixed upstream in Abdullah's PR), so make
# sure it's there; omarchy.menu stays disabled as his installer intends.
if not any(p.get("id") == "nomanbinbasheer.menu" for p in data.get("plugins", [])):
    data.setdefault("plugins", []).append({"id": "nomanbinbasheer.menu"})
if "omarchy.menu" not in data.get("disabledPlugins", []):
    data.setdefault("disabledPlugins", []).append("omarchy.menu")
# No traffic-light / minimize overlay.
data["plugins"] = [p for p in data.get("plugins", []) if p.get("id") != "nomanbinbasheer.macos-inline-lights"]

# Use Noman's CPU/RAM widget in place of ours, and his prayer times right after the tray.
for item in right:
    if item.get("id") == "abdullah.system-usage":
        item["id"] = "nomanbinbasheer.system-usage"
if "nomanbinbasheer.prayer-times" not in ids(right):
    at = ids(right).index("omarchy.tray") + 1 if "omarchy.tray" in ids(right) else 0
    right.insert(at, {"id": "nomanbinbasheer.prayer-times"})

# Omarchy's status indicators (stay awake, recording, DND...) sit with the other
# menu bar extras on the right, not alone in the empty centre.
for sec in ("centerBegin", "center", "centerEnd"):
    layout[sec] = [i for i in layout.get(sec, []) if i.get("id") != "omarchy.indicators"]
if "omarchy.indicators" not in ids(right):
    right.insert(0, {"id": "omarchy.indicators"})

# Keep our own tray entries as they were (no swapped-in replacements).
layout["tray"] = old.get("tray", layout.get("tray", []))
# One Wi-Fi: Abdullah's copy of Omarchy's network widget (full panel: QR share,
# speed test, details, DNS, networks; macOS SF Wi-Fi symbol) takes the place of
# Noman's Wi-Fi menu, and no second copy sits in the drawer.
layout["tray"] = [i for i in layout["tray"] if not (isinstance(i, dict) and i.get("id") in ("omarchy.network", "abdullah.network"))]
if "nomanbinbasheer.macos-wifi" in ids(right):
    at = ids(right).index("nomanbinbasheer.macos-wifi")
    right[:] = [i for i in right if i.get("id") != "abdullah.network"]
    at = ids(right).index("nomanbinbasheer.macos-wifi")
    right[at] = {"id": "abdullah.network"}

json.dump(data, open(path, "w"), indent=2, sort_keys=True); open(path, "a").write("\n")
print("Bar right:", " · ".join(ids(right)))
PY

# Weather with the temperature next to the icon: built from Noman's installed
# weather widget as abdullah.macos-weather (his repo carries no license, so the
# copy isn't kept in these dotfiles), and used on the bar instead of his.
wsrc="$CFG/omarchy/plugins/nomanbinbasheer.macos-weather"
wdst="$CFG/omarchy/plugins/abdullah.macos-weather"
if [[ -f "$wsrc/BarWidget.qml" ]]; then
  rm -rf "$wdst" && cp -r "$wsrc" "$wdst" && rm -rf "$wdst/__pycache__"
  python3 - "$wdst" <<'PY'
import json, pathlib, sys
d = pathlib.Path(sys.argv[1])
m = json.loads((d / "manifest.json").read_text())
m.update(id="abdullah.macos-weather", name="Weather (macOS, with temperature)")
m.setdefault("barWidget", {})["displayName"] = "Weather (macOS)"
(d / "manifest.json").write_text(json.dumps(m, indent=2) + "\n")
for f in ("BarWidget.qml", "Panel.qml"):
    p = d / f
    p.write_text(p.read_text().replace('"nomanbinbasheer.macos-weather"', '"abdullah.macos-weather"'))
p = d / "BarWidget.qml"; s = p.read_text()
s = s.replace('  implicitWidth: Style.space(30)\n', '  readonly property string tempText: panelLoader.item && panelLoader.item.reportTempNum !== "" ? panelLoader.item.reportTempNum + "°" : ""\n  implicitWidth: pill.width + Style.space(2)\n', 1)
s = s.replace('    Rectangle {\n      anchors.centerIn: parent\n      width: Style.space(28)', '    Rectangle {\n      id: pill\n      anchors.centerIn: parent\n      width: Math.max(Style.space(28), weatherRow.implicitWidth + Style.space(14))', 1)
s = s.replace('      Image {\n        anchors.centerIn: parent\n        width: Style.space(16)', '      Row {\n        id: weatherRow\n        anchors.centerIn: parent\n        spacing: Style.space(4)\n      Image {\n        anchors.verticalCenter: parent.verticalCenter\n        width: Style.space(16)', 1)
s = s.replace('        Behavior on scale { NumberAnimation { duration: Style.duration(100); easing.type: Easing.OutCubic } }\n      }\n    }', '''        Behavior on scale { NumberAnimation { duration: Style.duration(100); easing.type: Easing.OutCubic } }
      }
      Text {
        anchors.verticalCenter: parent.verticalCenter
        visible: root.tempText !== ""
        textFormat: Text.PlainText
        text: root.tempText
        color: root.bar ? root.bar.barForeground : "white"
        font.family: "SF Pro Text"
        font.pixelSize: Style.space(13)
        font.weight: Font.Medium
      }
      }
    }''', 1)
p.write_text(s)
PY
  jq '.bar.layout.right |= map(if .id == "nomanbinbasheer.macos-weather" then .id = "abdullah.macos-weather" else . end)' \
    "$CFG/omarchy/shell.json" > "$CFG/omarchy/shell.json.tmp" && mv "$CFG/omarchy/shell.json.tmp" "$CFG/omarchy/shell.json"
fi

# macOS glass for every shell popup: smoky grey tint over the blur, gradient rim.
toml="$CFG/omarchy/shell.toml"
if ! grep -q '^# BEGIN macos-glass' "$toml" 2>/dev/null; then
  cat >> "$toml" <<'TOML'

# BEGIN macos-glass (omarchy-macos/install.sh)
[popups]
background       = "#2b2b2e"
background-alpha = 0.56
text             = "#ffffff"
border           = "rgba(ffffffa8) rgba(ffffff1f) rgba(ffffff14) rgba(ffffff85) 135deg"
border-alpha     = 1.0
border-width     = 1

[tooltip]
background       = "#2b2b2e"
background-alpha = 0.82
text             = "#ffffff"
border           = "#ffffff"
border-alpha     = 0.22
# END macos-glass
TOML
fi

# Motion matters for the glass look; Omarchy's no-animations toggle kills it.
omarchy toggle animations on >/dev/null 2>&1 || true

# No minimizing: Omarchy's Super+M hides windows into the dock, which is hidden.
binds="$CFG/hypr/bindings.lua"
if [[ -f "$binds" ]] && ! grep -q 'hl.unbind("SUPER + M")' "$binds"; then
  printf '\n-- No minimizing: the dock is hidden, so a minimized window would be lost.\nhl.unbind("SUPER + M")\n' >> "$binds"
fi

# Tahoe's menu bar is 24pt (the installer sets 28).
sed -i 's/^size-horizontal = 28$/size-horizontal = 24/' "$CFG/omarchy/shell.toml"

rm -rf "$CFG/omarchy/plugins/nomanbinbasheer.macos-inline-lights" "$CFG/omarchy/bin/macos-inline-lights-state"

# Put back windows the macOS tools touched: ones parked by the minimize button
# return to their workspace, and ones floated by snapping/zoom are tiled again.
# Only windows recorded in those tools' own state files are changed.
if command -v hyprctl >/dev/null && hyprctl version >/dev/null 2>&1; then
  python3 "$(dirname -- "$(readlink -f -- "$0")")/restore-windows.py" || true
fi

# 6. Reload
if $restart; then
  hyprctl reload >/dev/null 2>&1 || true
  errs="$(hyprctl configerrors 2>/dev/null || true)"
  [[ -z "$errs" || "$errs" == *"no errors"* ]] || echo "Hyprland config errors: $errs"
  omarchy restart shell
fi
echo "Done. To undo: tar -xzf '$backup' -C '$CFG' && omarchy restart shell && hyprctl reload"
