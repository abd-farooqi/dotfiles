#!/usr/bin/env python3
"""Undo what omarchy-macos window tools did to windows.

Windows parked by the minimize button (special:minimized) go back to their
workspace, and windows floated by macOS snapping/zoom are tiled again. Only
windows recorded in those tools' own state files are touched, so dialogs and
other windows that are meant to float stay as they are.
"""
import json
import os
import subprocess

uid = os.getuid()


def load(name):
    try:
        with open(f"/tmp/omarchy-macos-{name}-{uid}.json") as f:
            return json.load(f)
    except (OSError, ValueError):
        return {}


snapped, minimized = load("snap"), load("minimized")
clients = json.loads(subprocess.run(["hyprctl", "clients", "-j"], capture_output=True, text=True).stdout or "[]")

for c in clients:
    addr, ws = c["address"], c["workspace"]["name"]
    sel = f"address:{addr}"
    cmds = []
    if ws == "special:minimized":
        info = minimized.get(addr, {})
        target = info.get("ws_id", 1)
        cmds.append(f'hl.dispatch(hl.dsp.window.move({{ workspace = "{target}", follow = false, window = "{sel}" }}))')
        if not info.get("floating", False):
            cmds.append(f'hl.dispatch(hl.dsp.window.float({{ action = "off", window = "{sel}" }}))')
    elif addr in snapped and c.get("floating"):
        cmds.append(f'hl.dispatch(hl.dsp.window.float({{ action = "off", window = "{sel}" }}))')
    for t in c.get("tags") or []:
        if "omarchy-minimized-from-" in t:
            cmds.append(f'hl.dispatch(hl.dsp.window.tag({{ tag = "-{t.rstrip("*")}", window = "{sel}" }}))')
    if cmds:
        subprocess.run(["hyprctl", "eval", "\n".join(cmds)], capture_output=True)
        print("Restored:", c["class"], "-", c["title"][:50])

for name in ("snap", "minimized"):
    try:
        os.remove(f"/tmp/omarchy-macos-{name}-{uid}.json")
    except OSError:
        pass
