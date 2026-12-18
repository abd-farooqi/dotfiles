#!/usr/bin/env bash
# Install the Wi-Fi hotspot bar widget (create_ap) for the Omarchy bar.
set -euo pipefail

repo_dir="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
plugin_id=abdullah.hotspot
dry_run=false
restart=true

usage() {
  printf '%s\n' 'Usage: ./setup-hotspot.sh [--dry-run] [--no-restart]' \
    'Install the hotspot bar widget, hotspot-ctl and hotspot-status.' \
    'Replaced files are backed up under ~/.local/state/dotfiles-backups/.'
}

for arg in "$@"; do
  case "$arg" in
    --dry-run) dry_run=true ;;
    --no-restart) restart=false ;;
    -h|--help) usage; exit 0 ;;
    *) printf 'Unknown option: %s\n' "$arg" >&2; usage >&2; exit 1 ;;
  esac
done

fail() { printf 'Error: %s\n' "$*" >&2; exit 1; }

for dep in jq iw pkexec; do
  command -v "$dep" >/dev/null || fail "Missing $dep."
done
[[ -x /usr/bin/create_ap ]] || fail 'Missing create_ap. Run: paru -S linux-wifi-hotspot'

plugin_src="$repo_dir/.config/omarchy/plugins/$plugin_id"
plugin_dst="$HOME/.config/omarchy/plugins/$plugin_id"
bin_dst="$HOME/.local/bin"
conf_dst="$HOME/.config/hotspot/hotspot.conf"
shell_json="$HOME/.config/omarchy/shell.json"

[[ -f "$plugin_src/Hotspot.qml" ]] || fail 'Missing bundled hotspot files in repository.'
jq -e --arg id "$plugin_id" '.id == $id and .schemaVersion == 1' "$plugin_src/manifest.json" >/dev/null \
  || fail "Invalid manifest: $plugin_id"

if $dry_run; then
  printf '%s\n' "Ready: widget -> $plugin_dst" "Scripts -> $bin_dst/hotspot-{ctl,status}" \
    "Settings -> $conf_dst (only if missing)" 'No files changed.'
  exit 0
fi

mkdir -p -- "$HOME/.local/state/dotfiles-backups"
backup_dir="$(mktemp -d "$HOME/.local/state/dotfiles-backups/hotspot-$(date +%Y%m%d-%H%M%S)-XXXXXX")"
for path in "$plugin_dst" "$bin_dst/hotspot-ctl" "$bin_dst/hotspot-status" "$shell_json"; do
  if [[ -e "$path" ]]; then cp -aL -- "$path" "$backup_dir/"; fi
done

mkdir -p -- "$plugin_dst" "$bin_dst" "$(dirname -- "$conf_dst")"
cp -R -- "$plugin_src/." "$plugin_dst/"
install -m 755 -- "$repo_dir/.local/bin/hotspot-ctl" "$repo_dir/.local/bin/hotspot-status" "$bin_dst/"

# Turn the hotspot back on at login when it was left on.
install -Dm 644 -- "$repo_dir/.config/systemd/user/hotspot-restore.service" "$HOME/.config/systemd/user/hotspot-restore.service"
systemctl --user daemon-reload 2>/dev/null || true
systemctl --user enable hotspot-restore.service >/dev/null 2>&1 || true

# Password-free on/off: a root-owned helper that only starts/stops create_ap,
# and a polkit rule allowing just that helper for this user. Needs sudo once.
if [[ "${HOTSPOT_SKIP_ROOT:-0}" != 1 ]]; then
  printf 'Installing the password-free hotspot helper (asks for sudo once)...\n'
  rule="$(mktemp)"
  sed "s/\"USER\"/\"$(id -un)\"/" "$repo_dir/hotspot/50-hotspot.rules" > "$rule"
  sudo install -o root -g root -m 755 "$repo_dir/hotspot/hotspot-root" /usr/local/bin/hotspot-root
  sudo install -o root -g root -m 644 "$rule" /etc/polkit-1/rules.d/50-hotspot.rules
  rm -f "$rule"
fi
if [[ ! -e "$conf_dst" ]]; then
  install -m 600 -- "$repo_dir/.config/hotspot/hotspot.conf.example" "$conf_dst"
  printf 'Set your hotspot name and password in the widget, or edit %s\n' "$conf_dst"
fi

# Put the widget right after the Wi-Fi icon, or at the end of the right section.
if [[ -f "$shell_json" ]]; then
  merged="$(mktemp)"
  jq --arg id "$plugin_id" '
    .bar.layout.right = (
      (.bar.layout.right // [])
      | if any(.[]; .id == $id) then .
        else (map(.id) | index("omarchy.network")) as $i
          | if $i == null then . + [{id: $id}] else .[:$i+1] + [{id: $id}] + .[$i+1:] end
        end
    )
  ' "$shell_json" > "$merged" && mv -f -- "$merged" "$shell_json"
fi

if $restart && command -v omarchy >/dev/null; then
  omarchy restart shell >/dev/null 2>&1 || true
fi

printf 'Installed. Backup: %s\n' "$backup_dir"
