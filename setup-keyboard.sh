#!/usr/bin/env bash
# Install the phonetic Urdu/Pashto keyboard layouts and the typing overlay.
set -euo pipefail

repo_dir="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
plugin_id=abdullah.keyboard-overlay
layouts='us,phonetic,phonetic'
variants=',urdu,pashto'
dry_run=false
reload=true

usage() {
  printf '%s\n' 'Usage: ./setup-keyboard.sh [--dry-run] [--no-reload]' \
    'Install phonetic Urdu/Pashto layouts (English, Urdu, Pashto) and the typing overlay.' \
    'Replaced files are backed up under ~/.local/state/dotfiles-backups/.'
}

for arg in "$@"; do
  case "$arg" in
    --dry-run) dry_run=true ;;
    --no-reload) reload=false ;;
    -h|--help) usage; exit 0 ;;
    *) printf 'Unknown option: %s\n' "$arg" >&2; usage >&2; exit 1 ;;
  esac
done

fail() { printf 'Error: %s\n' "$*" >&2; exit 1; }

command -v jq >/dev/null || fail 'Missing jq. Run: sudo pacman -S --needed jq'
python3 -I "$repo_dir/tools/gen-xkb.py" --check || fail 'Layout file is stale. Run tools/gen-xkb.py first.'

symbols_src="$repo_dir/.config/xkb/symbols/phonetic"
plugin_src="$repo_dir/.config/omarchy/plugins/$plugin_id"
symbols_dst="$HOME/.config/xkb/symbols/phonetic"
plugin_dst="$HOME/.config/omarchy/plugins/$plugin_id"
shell_json="$HOME/.config/omarchy/shell.json"
input_lua="$HOME/.config/hypr/input.lua"

if command -v xkbcli >/dev/null; then
  for variant in urdu pashto; do
    XDG_CONFIG_HOME="$repo_dir/.config" xkbcli compile-keymap --layout phonetic --variant "$variant" >/dev/null \
      || fail "Layout $variant does not compile."
  done
fi

edit_input=false
if [[ -f "$input_lua" ]]; then
  if grep -qE '^\s*kb_layout\s*=\s*"[^"]*",?\s*$' "$input_lua" \
    && grep -qE '^\s*kb_variant\s*=\s*"[^"]*",?\s*$' "$input_lua"; then
    edit_input=true
  fi
fi

if $dry_run; then
  printf '%s\n' "Ready: layouts -> $symbols_dst" "Overlay -> $plugin_dst"
  if $edit_input; then
    printf '%s\n' "Hyprland layouts in $input_lua -> \"$layouts\" / \"$variants\""
  else
    printf '%s\n' "Would not edit Hyprland config; set kb_layout=\"$layouts\" kb_variant=\"$variants\" by hand."
  fi
  printf '%s\n' 'No files changed.'
  exit 0
fi

mkdir -p -- "$HOME/.local/state/dotfiles-backups"
backup_dir="$(mktemp -d "$HOME/.local/state/dotfiles-backups/keyboard-$(date +%Y%m%d-%H%M%S)-XXXXXX")"
for path in "$symbols_dst" "$plugin_dst" "$shell_json" "$input_lua"; do
  if [[ -e "$path" ]]; then cp -aL -- "$path" "$backup_dir/"; fi
done

mkdir -p -- "$(dirname -- "$symbols_dst")" "$plugin_dst"
cp -- "$symbols_src" "$symbols_dst"
cp -R -- "$plugin_src/." "$plugin_dst/"
chmod +x "$plugin_dst/KeyboardActivity.py"

if [[ -f "$shell_json" ]]; then
  merged="$(mktemp)"
  jq --arg id "$plugin_id" '.plugins = ((.plugins // []) | if any(.[]; .id == $id) then . else . + [{id: $id}] end)' \
    "$shell_json" > "$merged" && mv -f -- "$merged" "$shell_json"
else
  mkdir -p -- "$(dirname -- "$shell_json")"
  printf '{"plugins":[{"id":"%s"}]}\n' "$plugin_id" > "$shell_json"
fi

if $edit_input; then
  sed -i -E \
    -e "s/^(\s*kb_layout\s*=\s*)\"[^\"]*\"/\1\"$layouts\"/" \
    -e "s/^(\s*kb_variant\s*=\s*)\"[^\"]*\"/\1\"$variants\"/" \
    "$input_lua"
else
  printf 'Note: set kb_layout = "%s" and kb_variant = "%s" in your Hyprland input config.\n' "$layouts" "$variants"
fi

printf 'Installed. Backup: %s\n' "$backup_dir"

if $reload && command -v hyprctl >/dev/null; then
  hyprctl reload >/dev/null
  errors="$(hyprctl configerrors 2>/dev/null | grep -v '^\s*$' || true)"
  [[ -z "$errors" ]] || printf 'Hyprland config errors:\n%s\n' "$errors" >&2
fi

if ! id -nG | tr ' ' '\n' | grep -qx input; then
  printf '%s\n' '' 'The overlay needs to read the keyboard. Run this once, then log out and back in:' \
    "  sudo usermod -aG input $USER"
fi
