#!/usr/bin/env bash
# Install waycorrect automatic Wayland/Hyprland autocorrect daemon and Omarchy bar toggle.
set -euo pipefail

repo_dir="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
plugin_id=abdullah.waycorrect
dry_run=false
restart=true
rebuild_dicts=false

usage() {
  printf '%s\n' 'Usage: ./setup-waycorrect.sh [--dry-run] [--no-restart] [--rebuild-dicts]' \
    'Install waycorrect daemon, curated dictionaries, systemd user service, and Omarchy bar toggle.' \
    'Replaced files are backed up under ~/.local/state/dotfiles-backups/.'
}

for arg in "$@"; do
  case "$arg" in
    --dry-run) dry_run=true ;;
    --no-restart) restart=false ;;
    --rebuild-dicts) rebuild_dicts=true ;;
    -h|--help) usage; exit 0 ;;
    *) printf 'Unknown option: %s\n' "$arg" >&2; usage >&2; exit 1 ;;
  esac
done

fail() { printf 'Error: %s\n' "$*" >&2; exit 1; }

for dep in jq wtype unmunch; do
  command -v "$dep" >/dev/null || fail "Missing $dep. Run: sudo pacman -S --needed jq wtype hunspell"
done
if ! command -v uv >/dev/null && ! command -v python3 >/dev/null; then
  fail 'Missing uv or python3.'
fi

bin_src="$repo_dir/.local/bin/waycorrect"
service_src="$repo_dir/.config/systemd/user/waycorrect.service"
plugin_src="$repo_dir/.config/omarchy/plugins/$plugin_id"
dict_builder="$repo_dir/tools/build-waycorrect-dicts.py"

bin_dst="$HOME/.local/bin/waycorrect"
data_dir="$HOME/.local/share/waycorrect"
venv_py="$data_dir/venv/bin/python"
service_dst="$HOME/.config/systemd/user/waycorrect.service"
plugin_dst="$HOME/.config/omarchy/plugins/$plugin_id"
shell_json="$HOME/.config/omarchy/shell.json"

[[ -f "$bin_src" && -f "$service_src" && -f "$plugin_src/BarWidget.qml" && -f "$dict_builder" ]] \
  || fail 'Missing bundled waycorrect files in repository.'
jq -e --arg id "$plugin_id" '.id == $id and .schemaVersion == 1' "$plugin_src/manifest.json" >/dev/null \
  || fail "Invalid manifest: $plugin_id"

if $dry_run; then
  printf '%s\n' \
    "Ready: daemon -> $bin_dst" \
    "Service -> $service_dst" \
    "Bar toggle -> $plugin_dst" \
    "Dictionaries -> $data_dir/{valid_words.txt,misspellings.tsv}" \
    'No files changed.'
  exit 0
fi

mkdir -p -- "$HOME/.local/state/dotfiles-backups"
backup_dir="$(mktemp -d "$HOME/.local/state/dotfiles-backups/waycorrect-$(date +%Y%m%d-%H%M%S)-XXXXXX")"
for path in "$bin_dst" "$service_dst" "$plugin_dst" "$shell_json"; do
  if [[ -e "$path" ]]; then cp -aL -- "$path" "$backup_dir/"; fi
done

mkdir -p -- "$HOME/.local/bin" "$data_dir" "$(dirname -- "$service_dst")" "$plugin_dst"

if [[ ! -x "$venv_py" ]]; then
  if command -v uv >/dev/null; then
    uv venv "$data_dir/venv"
    uv pip install --python "$venv_py" evdev symspellpy
  else
    python3 -m venv "$data_dir/venv"
    "$venv_py" -m pip install --quiet evdev symspellpy
  fi
fi

if $rebuild_dicts || [[ ! -f "$data_dir/valid_words.txt" || ! -f "$data_dir/misspellings.tsv" ]]; then
  "$venv_py" "$dict_builder"
fi

{
  printf '#!%s\n' "$venv_py"
  tail -n +2 "$bin_src"
} > "$bin_dst"
chmod +x "$bin_dst"

cp -- "$service_src" "$service_dst"
cp -R -- "$plugin_src/." "$plugin_dst/"

if [[ -f "$shell_json" ]]; then
  merged="$(mktemp)"
  jq --arg id "$plugin_id" '
    .bar.layout.centerEnd = (
      (.bar.layout.centerEnd // [])
      | if any(.[]; .id == $id) then . else . + [{id: $id}] end
    )
  ' "$shell_json" > "$merged" && mv -f -- "$merged" "$shell_json"
fi

if command -v systemctl >/dev/null; then
  systemctl --user daemon-reload || true
  systemctl --user enable --now waycorrect.service || true
fi

if $restart && command -v omarchy-shell >/dev/null; then
  omarchy-shell shell rescanPlugins >/dev/null 2>&1 || true
fi

printf 'Installed. Backup: %s\n' "$backup_dir"
if ! id -nG | tr ' ' '\n' | grep -qx input; then
  printf '%s\n' '' 'waycorrect needs to read the keyboard. Run this once, then log out and back in:' \
    "  sudo usermod -aG input $USER"
fi
