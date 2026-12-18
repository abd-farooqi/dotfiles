#!/usr/bin/env python3
"""Use Noman's Liquid Glass restyles of the abdullah.* widgets, with upgrades.

omarchy-macos bundles restyled copies of abdullah.system-usage and
abdullah.prayer-times. This copies them into the staging plugin folder under
Noman's own prefix (nomanbinbasheer.system-usage / nomanbinbasheer.prayer-times),
so they never collide with the original abdullah.* widgets, and adds:

  * system-usage: a live CPU sparkline in the menu bar instead of the static
    heartbeat icon (the high-load dot stays), and a live 60-second usage graph
    in the popup instead of the flat progress track.

Usage: noman-widgets.py <repo-plugins-dir> <stage-plugins-dir>
"""
import json
import pathlib
import shutil
import sys

src_root, dst_root = (pathlib.Path(p) for p in sys.argv[1:3])


def import_widget(name):
    src = src_root / f"abdullah.{name}"
    dst = dst_root / f"nomanbinbasheer.{name}"
    if not src.is_dir():
        return None
    shutil.rmtree(dst, ignore_errors=True)
    shutil.copytree(src, dst, ignore=shutil.ignore_patterns("__pycache__", "*.pyc"))
    for f in dst.rglob("*"):
        if f.is_file() and f.suffix in (".qml", ".js", ".json", ".sh", ".py"):
            text = f.read_text()
            new = text.replace(f"abdullah.{name}", f"nomanbinbasheer.{name}")
            if new != text:
                f.write_text(new)
    manifest = dst / "manifest.json"
    m = json.loads(manifest.read_text())
    m["id"] = f"nomanbinbasheer.{name}"
    m["author"] = "Noman Bin Basheer (Liquid Glass restyle of Abdullah's widget)"
    manifest.write_text(json.dumps(m, indent=2) + "\n")
    return dst


def must_replace(text, old, new, what):
    if old not in text:
        print(f"  ! upstream changed, skipped: {what}")
        return text
    return text.replace(old, new, 1)


usage = import_widget("system-usage")
if usage and "cpuHistory" in (usage / "BarWidget.qml").read_text():
    # Upstream already has the live graphs (merged from Abdullah's PR).
    print("  ✓ nomanbinbasheer.system-usage (live graphs already upstream)")
    usage = None
if usage:
    p = usage / "BarWidget.qml"
    s = p.read_text()

    # Keep the last 60 one-second samples of CPU and RAM.
    s = must_replace(s, "  property var cpu: null\n",
        "  property var cpu: null\n"
        "  property var cpuHistory: []\n"
        "  property var ramHistory: []\n"
        "  function pushHistory(list, value) {\n"
        "    var next = list.concat([Math.max(0, Math.min(100, Number(value) || 0))])\n"
        "    return next.length > 60 ? next.slice(next.length - 60) : next\n"
        "  }\n",
        "history properties")
    s = must_replace(s, "      root.cpu = Model.cpuPercent(root.previousSamples.cpu, samples.cpu)\n",
        "      root.cpu = Model.cpuPercent(root.previousSamples.cpu, samples.cpu)\n"
        "      if (root.cpu !== null) root.cpuHistory = root.pushHistory(root.cpuHistory, root.cpu)\n",
        "cpu history")
    s = must_replace(s, "    onLoaded: root.ram = Model.memory(text())\n",
        "    onLoaded: {\n"
        "      root.ram = Model.memory(text())\n"
        "      if (root.ram) root.ramHistory = root.pushHistory(root.ramHistory, root.ram.percent)\n"
        "    }\n",
        "ram history")

    # Menu bar: live CPU sparkline in place of the heartbeat symbol.
    a = s.find("    SfIcon {\n      anchors.centerIn: parent\n      iconSize: Style.space(15.5)\n      icon: root.barFgIsLight ? \"waveform-path-ecg\"")
    if a < 0:
        print("  ! upstream changed, skipped: bar sparkline")
    else:
        b = s.index("    }\n", s.index("Behavior on scale", a)) + len("    }\n")
        s = s[:a] + '''    // Live CPU sparkline (last 30 s), like an iStat Menus graph.
    Canvas {
      id: barSpark
      anchors.centerIn: parent
      width: Style.space(22)
      height: Style.space(13)
      opacity: root.opened ? 1.0 : 0.92
      scale: activityMa.pressed ? 0.92 : 1.0
      Behavior on scale { NumberAnimation { duration: Style.duration(90); easing.type: Easing.OutCubic } }
      readonly property var points: root.cpuHistory.slice(-30)
      readonly property color ink: root.bar ? root.bar.barForeground : "white"
      onPointsChanged: requestPaint()
      onInkChanged: requestPaint()
      onPaint: {
        var ctx = getContext("2d")
        ctx.clearRect(0, 0, width, height)
        var pts = points
        var n = 30
        var step = width / (n - 1)
        var x0 = width - (pts.length - 1) * step
        function y(v) { return height - 1 - (height - 2) * v / 100 }
        // Baseline so the graph never looks empty.
        ctx.strokeStyle = Qt.rgba(ink.r, ink.g, ink.b, 0.28)
        ctx.lineWidth = 1
        ctx.beginPath(); ctx.moveTo(0, height - 0.5); ctx.lineTo(width, height - 0.5); ctx.stroke()
        if (pts.length < 2) return
        ctx.beginPath()
        ctx.moveTo(x0, height)
        for (var i = 0; i < pts.length; i++) ctx.lineTo(x0 + i * step, y(pts[i]))
        ctx.lineTo(width, height)
        ctx.closePath()
        ctx.fillStyle = Qt.rgba(ink.r, ink.g, ink.b, 0.30)
        ctx.fill()
        ctx.beginPath()
        for (var j = 0; j < pts.length; j++) {
          if (j === 0) ctx.moveTo(x0, y(pts[0])); else ctx.lineTo(x0 + j * step, y(pts[j]))
        }
        ctx.strokeStyle = Qt.rgba(ink.r, ink.g, ink.b, 0.95)
        ctx.lineWidth = 1.4
        ctx.lineJoin = "round"
        ctx.stroke()
      }
    }
''' + s[b:]

    # Popup: live 60 s usage graph instead of the flat progress track.
    a = s.find("                  // Sleek Tahoe 6px progress track\n")
    if a < 0:
        print("  ! upstream changed, skipped: popup graph")
    else:
        # The track is one Rectangle (with a child Rectangle indented deeper);
        # cut through the outer Rectangle's closing brace at this indent.
        b = s.index("\n                  }\n", a) + len("\n                  }\n")
        s = s[:a] + '''                  // Live usage over the last minute, in the CPU/RAM accent colour.
                  Canvas {
                    id: usageGraph
                    width: parent.width
                    height: Style.space(42)
                    readonly property var points: root.cpuPanel ? root.cpuHistory : root.ramHistory
                    readonly property color accent: root.activeAccent
                    onPointsChanged: requestPaint()
                    onAccentChanged: requestPaint()
                    onWidthChanged: requestPaint()
                    onPaint: {
                      var ctx = getContext("2d")
                      ctx.clearRect(0, 0, width, height)
                      var r = Math.min(8, height / 2)
                      // Track
                      ctx.fillStyle = Qt.rgba(1, 1, 1, 0.08)
                      ctx.beginPath(); ctx.roundedRect(0, 0, width, height, r, r); ctx.fill()
                      ctx.strokeStyle = Qt.rgba(1, 1, 1, 0.10)
                      ctx.lineWidth = 1
                      for (var g = 1; g < 4; g++) {
                        var gy = Math.round(height * g / 4) + 0.5
                        ctx.beginPath(); ctx.moveTo(6, gy); ctx.lineTo(width - 6, gy); ctx.stroke()
                      }
                      var pts = points
                      if (pts.length < 2) return
                      var n = 60
                      var step = (width - 2) / (n - 1)
                      var x0 = width - 1 - (pts.length - 1) * step
                      function y(v) { return height - 2 - (height - 6) * v / 100 }
                      ctx.save()
                      ctx.beginPath(); ctx.roundedRect(0, 0, width, height, r, r); ctx.clip()
                      var grad = ctx.createLinearGradient(0, 0, 0, height)
                      grad.addColorStop(0, Qt.rgba(accent.r, accent.g, accent.b, 0.55))
                      grad.addColorStop(1, Qt.rgba(accent.r, accent.g, accent.b, 0.04))
                      ctx.beginPath()
                      ctx.moveTo(x0, height)
                      for (var i = 0; i < pts.length; i++) ctx.lineTo(x0 + i * step, y(pts[i]))
                      ctx.lineTo(width - 1, height)
                      ctx.closePath()
                      ctx.fillStyle = grad
                      ctx.fill()
                      ctx.beginPath()
                      for (var j = 0; j < pts.length; j++) {
                        if (j === 0) ctx.moveTo(x0, y(pts[0])); else ctx.lineTo(x0 + j * step, y(pts[j]))
                      }
                      ctx.strokeStyle = Qt.rgba(accent.r, accent.g, accent.b, 1)
                      ctx.lineWidth = 1.8
                      ctx.lineJoin = "round"
                      ctx.stroke()
                      ctx.restore()
                    }
                  }
''' + s[b:]
    p.write_text(s)
    print("  ✓ nomanbinbasheer.system-usage (live bar sparkline + popup graph)")

if import_widget("prayer-times"):
    print("  ✓ nomanbinbasheer.prayer-times")


# Control Center: a Personal Hotspot pill above the Display bar, driven by
# Abdullah's hotspot-ctl / hotspot-status (only when those are installed).
cc = dst_root / "nomanbinbasheer.macos-control-center" / "BarWidget.qml"
hotspot_installed = (pathlib.Path.home() / ".local/bin/hotspot-status").exists()
if cc.exists() and hotspot_installed and "hotspotOn" not in cc.read_text():
    s = cc.read_text()
    s = must_replace(s, "  property bool popupOpen: false\n", '''  property bool popupOpen: false

  // Personal Hotspot (hotspot-ctl / hotspot-status), refreshed while open.
  property bool hotspotOn: false
  property int hotspotClients: 0
  property string hotspotName: ""
  readonly property string hotspotBin: Quickshell.env("HOME") + "/.local/bin/"
  function refreshHotspot() { if (!hotspotStatusProc.running) hotspotStatusProc.running = true }
  onPopupOpenChanged: if (popupOpen) refreshHotspot()
  Process {
    id: hotspotStatusProc
    command: [root.hotspotBin + "hotspot-status"]
    stdout: StdioCollector {
      waitForEnd: true
      onStreamFinished: {
        try {
          var d = JSON.parse(text)
          root.hotspotOn = !!d.on
          root.hotspotName = d.ssid || ""
          root.hotspotClients = (d.clients || []).length
        } catch (e) {}
      }
    }
  }
  Process {
    id: hotspotToggleProc
    command: [root.hotspotBin + "hotspot-ctl", "toggle"]
    onExited: root.refreshHotspot()
  }
  Timer { interval: 3000; repeat: true; running: root.popupOpen; onTriggered: root.refreshHotspot() }
''', "hotspot state")
    s = must_replace(s, "        // ROW 5: Full-Width Display Floating Liquid Glass Bar", '''        // Personal Hotspot pill (green when on, like macOS)
        LiquidGlassTile {
          width: parent.width
          height: Style.space(64)
          radius: height / 2
          hovered: hotspotPillMa.containsMouse

          RowLayout {
            anchors.fill: parent
            anchors.leftMargin: Style.space(13)
            anchors.rightMargin: Style.space(16)
            spacing: Style.space(11)

            Rectangle {
              width: Style.space(42); height: width; radius: width / 2
              color: root.hotspotOn ? "#30D158" : root.inactiveCircle
              opacity: hotspotToggleProc.running ? 0.6 : 1
              Behavior on color { ColorAnimation { duration: Style.duration(150); easing.type: Easing.OutCubic } }
              SfIcon { anchors.centerIn: parent; width: Style.space(22); height: Style.space(22); icon: "antenna-radiowaves-left-right" }
              MouseArea {
                anchors.fill: parent
                cursorShape: Qt.PointingHandCursor
                onClicked: {
                  if (hotspotToggleProc.running) return
                  root.hotspotOn = !root.hotspotOn
                  hotspotToggleProc.running = true
                }
              }
            }
            Column {
              Layout.fillWidth: true
              spacing: Style.space(1)
              Text { textFormat: Text.PlainText; text: "Personal Hotspot"; color: root.primaryText; font.family: root.uiFont; font.pixelSize: Style.space(14); font.weight: Font.DemiBold }
              Text {
                width: parent.width
                textFormat: Text.PlainText
                elide: Text.ElideRight
                text: !root.hotspotOn ? "Off"
                  : root.hotspotName + " · " + root.hotspotClients + (root.hotspotClients === 1 ? " device" : " devices")
                color: root.secondaryText
                font.family: root.uiFont
                font.pixelSize: Style.space(12.5)
              }
            }
          }

          MouseArea {
            id: hotspotPillMa
            anchors.fill: parent
            anchors.leftMargin: Style.space(62)
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onClicked: {
              root.close()
              if (root.bar) root.bar.run("omarchy-shell hotspot open")
            }
          }
        }

        // ROW 5: Full-Width Display Floating Liquid Glass Bar''', "hotspot pill")
    cc.write_text(s)
    print("  ✓ Control Center: Personal Hotspot pill")


# Prayer times offline: Noman's design, fed by Abdullah's calendar.py (saved city
# in ~/.config/omarchy/prayer-location.json, monthly timetable cached in
# ~/.cache/omarchy-prayer-times), so it works offline and doesn't follow the IP/VPN.
prayer = dst_root / "nomanbinbasheer.prayer-times"
engine = next((p for p in (
    pathlib.Path(__file__).resolve().parent.parent / ".config/omarchy/plugins/abdullah.prayer-times/calendar.py",
    pathlib.Path.home() / ".config/omarchy/plugins/abdullah.prayer-times/calendar.py",
) if p.exists()), None)
if prayer.is_dir() and engine and "calendar.py" not in (prayer / "BarWidget.qml").read_text():
    shutil.copy(engine, prayer / "calendar.py")
    p = prayer / "BarWidget.qml"
    s = p.read_text()
    a = s.find("  function refresh() {\n    if (locate.running || fetch.running) return")
    b = s.find("  Component.onCompleted: refresh()")
    if a < 0 or b < 0:
        print("  ! upstream changed, skipped: offline prayer times")
    else:
        s = s[:a] + '''  // Offline engine: calendar.py prints the saved city, this month's cached
  // timetable (downloaded once per month) and the UTC offset. `force` re-downloads.
  function refresh(force) {
    if (calendarProc.running) return
    var script = decodeURIComponent(Qt.resolvedUrl("calendar.py").toString().replace(/^file:\\/\\//, ""))
    calendarProc.command = ["python3", script].concat(force === true ? ["--refresh"] : [])
    calendarProc.running = true
  }

''' + s[b:]
        # Replace the IP lookup + online fetch processes with the engine's output.
        a = s.find("  Process {\n    id: locate")
        b = s.find("  // ==================== REUSABLE APPLE LIQUID GLASS SURFACE")
        s = s[:a] + '''  Process {
    id: calendarProc
    stdout: StdioCollector {
      waitForEnd: true
      onStreamFinished: {
        try {
          var result = JSON.parse(text)
          if (result.city && result.city !== root.city) root.days = []
          root.city = result.city || ""
          root.location = { timezone: { offset: Number(result.offset) || 0 } }
          root.days = Array.isArray(result.days) ? result.days : []
          root.loadedDay = Model.dayKey(root.now, root.utcOffset)
          // "· showing saved times" is informational; only block when nothing is cached.
          root.errorText = root.days.length ? "" : (result.error || "No saved timetable yet. Click refresh while online.")
        } catch (error) {
          root.errorText = "Unable to read prayer times. Click refresh to retry."
        }
      }
    }
  }

''' + s[b:]
        s = s.replace("locate.running || fetch.running", "calendarProc.running")
        s = s.replace("onClicked: root.refresh()", "onClicked: root.refresh(true)", 1)
        s = s.replace("Auto location by IP · Karachi method (Hanafi)", "Saved city · works offline · Karachi method (Hanafi)", 1)
        p.write_text(s)
        print("  ✓ nomanbinbasheer.prayer-times (offline, saved city)")
