#!/usr/bin/env bash
# Checks the phonetic layouts and the keyboard setup script in a temporary home.
set -euo pipefail

repo_dir="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd)"
test_dir="$(mktemp -d -t keyboard-setup-test.XXXXXX)"
trap 'rm -rf -- "$test_dir"' EXIT

python3 -I "$repo_dir/tools/gen-xkb.py" --check
printf '%s\n' 'PASS: generated layout file matches layouts.json'

# key_for <variant> <codepoint> -> "<key name> <level>"
key_for() {
  XDG_CONFIG_HOME="$repo_dir/.config" xkbcli how-to-type --layout phonetic --variant "$1" --keysym "$(printf "0x%X" $((0x1000000 + $2)))" \
    | awk '$2 ~ /^A[A-Z][0-9][0-9]$/ { for (i = 3; i <= NF; i++) if ($i == "[") { print $2, $(i - 1); exit } }'
}
expect() {
  local got; got="$(key_for "$1" "$2")"
  [[ "$got" == "$3" ]] || { printf 'FAIL: %s %s typed by "%s", expected "%s"\n' "$1" "$2" "$got" "$3" >&2; exit 1; }
}
expect urdu 0x06A9 'AC08 1'    # ک on k
expect urdu 0x06AF 'AC05 1'    # گ on g
expect urdu 0x0691 'AD04 2'    # ڑ on Shift+r
expect urdu 0x06BA 'AB06 2'    # ں on Shift+n
expect urdu 0x064E 'AC01 3'    # zabar on AltGr+a
expect pashto 0x06AB 'AC05 1'  # ګ on g
expect pashto 0x069A 'AB02 2'  # ښ on Shift+x
expect pashto 0x0681 'AC07 2'  # ځ on Shift+j
expect pashto 0x0685 'AB03 2'  # څ on Shift+c
expect pashto 0x0696 'AB01 2'  # ږ on Shift+z
expect pashto 0x06D0 'AD06 1'  # ې on y
expect pashto 0x06CD 'AD06 2'  # ۍ on Shift+y
printf '%s\n' 'PASS: letters land on their phonetic keys'

python3 -I - "$repo_dir/.config/omarchy/plugins/abdullah.keyboard-overlay/layouts.json" <<'EOF'
import json, sys
data = json.load(open(sys.argv[1], encoding="utf-8"))
labels = [k["label"] for k in data["keys"]]
assert len(set(labels)) == len(labels), "duplicate key labels"
assert len({k["code"] for k in data["keys"]}) == len(labels), "duplicate key codes"
for layout in data["layouts"]:
    assert set(layout["map"]) == set(labels), f'{layout["variant"]}: map keys differ from key list'
    assert all(len(v) == 3 and v[0] for v in layout["map"].values()), f'{layout["variant"]}: bad entry'
EOF
printf '%s\n' 'PASS: overlay data is consistent'

home="$test_dir/home"
mkdir -p "$home/.config/hypr" "$home/.config/omarchy"
cat > "$home/.config/hypr/input.lua" <<'EOF'
hl.config({
  input = {
    kb_layout = "us,pk,af",
    kb_variant = ",urd-phonetic,ps",
    kb_options = "compose:caps",
  },
})
EOF
printf '%s\n' '{"idle":{"lock":300},"plugins":[{"id":"custom.service"}]}' > "$home/.config/omarchy/shell.json"
cp "$home/.config/hypr/input.lua" "$test_dir/input.before"

HOME="$home" bash "$repo_dir/setup-keyboard.sh" --dry-run >/dev/null
cmp "$home/.config/hypr/input.lua" "$test_dir/input.before"
[[ ! -e "$home/.config/xkb" ]]
printf '%s\n' 'PASS: dry run changes nothing'

HOME="$home" bash "$repo_dir/setup-keyboard.sh" --no-reload >/dev/null
backup="$(find "$home/.local/state/dotfiles-backups" -name input.lua | head -1)"
cmp "$backup" "$test_dir/input.before"
HOME="$home" bash "$repo_dir/setup-keyboard.sh" --no-reload >/dev/null
grep -q 'kb_layout = "us,phonetic,phonetic",' "$home/.config/hypr/input.lua"
grep -q 'kb_variant = ",urdu,pashto",' "$home/.config/hypr/input.lua"
grep -q 'kb_options = "compose:caps",' "$home/.config/hypr/input.lua"
cmp "$repo_dir/.config/xkb/symbols/phonetic" "$home/.config/xkb/symbols/phonetic"
diff -r "$repo_dir/.config/omarchy/plugins/abdullah.keyboard-overlay" "$home/.config/omarchy/plugins/abdullah.keyboard-overlay"
jq -e '.idle.lock == 300 and (.plugins | map(.id) == ["custom.service", "abdullah.keyboard-overlay"])' \
  "$home/.config/omarchy/shell.json" >/dev/null
cmp "$backup" "$test_dir/input.before"
printf '%s\n' 'PASS: install, settings kept, backup, repeat install'
