#!/usr/bin/env python3
"""Keep Omarchy's Wi-Fi tools in the omarchy-macos Wi-Fi menus.

Omarchy's network panel has "Share with QR code" and "Run speed test"; the
macOS Wi-Fi menu and Control Center Wi-Fi page dropped them. This adds both
rows above "Wi-Fi Settings…" in each, using Omarchy's own panels
(omarchy.wifiqr, omarchy.speedtest). Idempotent.

Usage: wifi-tools.py <plugins-dir>
"""
import pathlib
import sys

plugins = pathlib.Path(sys.argv[1])
MARK = "omarchy.wifiqr"


def rows(indent, height, radius, hover, text_color, font_px, left):
    def row(ident, label, command):
        return (
            f"{indent}Rectangle {{\n"
            f"{indent}  width: parent.width; height: Style.space({height}); radius: Style.space({radius})\n"
            f"{indent}  color: {ident}Ma.containsMouse ? {hover} : \"transparent\"\n"
            f"{indent}  Text {{ anchors.left: parent.left; anchors.leftMargin: Style.space({left}); anchors.verticalCenter: parent.verticalCenter; "
            f"textFormat: Text.PlainText; text: \"{label}\"; color: {text_color}; opacity: 0.9; font.family: root.uiFont; font.pixelSize: Style.space({font_px}) }}\n"
            f"{indent}  MouseArea {{ id: {ident}Ma; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; "
            f"onClicked: {{ root.close(); if (root.bar) root.bar.run(\"{command}\") }} }}\n"
            f"{indent}}}\n"
        )
    return (
        f"{indent}// Omarchy's network tools, kept from its network panel.\n"
        + row("wifiQr", "Share Network with QR Code…", "omarchy-shell shell summon omarchy.wifiqr '{}'")
        + row("wifiSpeed", "Run Speed Test…", "omarchy-shell shell summon omarchy.speedtest '{}'")
    )


# "Wi-Fi Settings…" toggles omarchy.network, which only exists while Omarchy's
# network widget is somewhere on the bar. Fall back to NetworkManager's own
# settings (nmtui) in a floating terminal when it isn't.
SETTINGS_OLD = 'root.bar.run("omarchy-shell omarchy.network toggle")'
SETTINGS_NEW = ('root.bar.run("omarchy-shell omarchy.network toggle 2>/dev/null'
                ' || omarchy-launch-floating-terminal-with-presentation nmtui")')


def patch(path, anchor, block):
    if not path.exists():
        return
    s = path.read_text()
    if MARK in s:
        print(f"  ✓ {path.parent.name}: Wi-Fi tools already present")
        return
    if anchor not in s:
        print(f"  ! upstream changed, skipped Wi-Fi tools in {path.parent.name}")
        return
    s = s.replace(anchor, block + anchor, 1)
    s = s.replace(SETTINGS_OLD, SETTINGS_NEW)
    path.write_text(s)
    print(f"  ✓ {path.parent.name}: Share Network (QR) and Speed Test")


# Wi-Fi menu bar dropdown
patch(
    plugins / "nomanbinbasheer.macos-wifi" / "BarWidget.qml",
    "        Rectangle {\n          width: parent.width; height: Style.space(30); radius: Style.space(8)\n          color: wsMa.containsMouse",
    rows("        ", 30, 8, "root.glassTileHover", "root.primaryText", 12, 6),
)

# Control Center > Wi-Fi page
patch(
    plugins / "nomanbinbasheer.macos-control-center" / "BarWidget.qml",
    "          Rectangle {\n            width: parent.width; height: Style.space(32); radius: Style.space(10)\n            color: wifiSetMa.containsMouse",
    rows("          ", 32, 10, "root.glassRowHover", "\"#FFFFFF\"", 12.5, 8),
)
