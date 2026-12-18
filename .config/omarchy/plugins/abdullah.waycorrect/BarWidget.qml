import QtQuick
import Quickshell
import Quickshell.Io
import qs.Commons
import qs.Ui

BarWidget {
  id: root
  moduleName: "abdullah.waycorrect"

  property bool enabled: false
  readonly property string waycorrectBin: Quickshell.env("HOME") + "/.local/bin/waycorrect"

  function refresh() {
    if (!statusProc.running) statusProc.running = true
  }

  function toggle() {
    if (!toggleProc.running) toggleProc.running = true
  }

  IpcHandler {
    target: "abdullah.waycorrect"
    function toggle(): void { root.toggle() }
    function refresh(): void { root.refresh() }
  }

  Component.onCompleted: refresh()

  Timer {
    interval: 15000
    running: true
    repeat: true
    onTriggered: root.refresh()
  }

  // Same answer as `waycorrect status` (service running and not paused), without
  // starting its Python environment (~230 ms) every 15 s.
  Process {
    id: statusProc
    command: ["sh", "-c", "systemctl --user is-active --quiet waycorrect.service && [ ! -e \"$HOME/.config/waycorrect/paused\" ] && echo on || echo off"]
    stdout: StdioCollector {
      waitForEnd: true
      onStreamFinished: root.enabled = text.trim() === "on"
    }
  }

  Process {
    id: toggleProc
    command: [root.waycorrectBin, "toggle"]
    stdout: StdioCollector {
      waitForEnd: true
      onStreamFinished: root.enabled = text.trim() === "on"
    }
  }

  // Hidden while autocorrect is paused (turn it on with: waycorrect toggle).
  visible: root.enabled
  implicitWidth: root.enabled ? button.implicitWidth : 0
  implicitHeight: button.implicitHeight

  MacBarButton {
    id: button
    anchors.fill: parent
    bar: root.bar
    icon: "textformat"
    tooltipText: "Autocorrect on · click to pause"
    onPressed: root.toggle()
  }
}
