import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Io
import qs.Commons
import qs.Commons as Commons
import qs.Ui

// Wi-Fi hotspot (create_ap) in the bar: the icon shows how many devices are
// connected; clicking it opens a panel to turn it on or off, rename it, change
// its password and see who is connected. Right click toggles it directly.
// State comes from ~/.local/bin/hotspot-status, actions go through
// ~/.local/bin/hotspot-ctl, and settings live in ~/.config/hotspot/hotspot.conf.
Panel {
  id: root
  moduleName: "abdullah.hotspot"
  ipcTarget: "hotspot"

  implicitWidth: button.implicitWidth
  implicitHeight: button.implicitHeight

  readonly property string home: Quickshell.env("HOME")
  readonly property color foreground: bar ? bar.foreground : Commons.Color.foreground
  readonly property color dim: Qt.darker(foreground, 1.55)
  readonly property string fontFamily: "SF Pro Text"

  property var hs: ({ on: false, ssid: "", password: "", channel: "", clients: [] })
  property bool busy: false
  property string message: ""
  property bool messageIsError: false
  property bool revealed: false

  // Share-to-join QR code (WIFI: URI, read by iPhone/Android cameras). Written to
  // the private runtime dir and regenerated whenever the name or password changes.
  property bool showQr: false
  property string qrSource: ""
  readonly property string qrPayload: hs.ssid && hs.password
    ? "WIFI:T:WPA;S:" + qrEscape(hs.ssid) + ";P:" + qrEscape(hs.password) + ";;" : ""
  function qrEscape(v) { return String(v).replace(/([\\;,:"])/g, "\\$1") }
  function makeQr() {
    if (qrPayload === "" || qrProc.running) return
    qrProc.running = true
  }
  onQrPayloadChanged: if (showQr) makeQr()
  onShowQrChanged: if (showQr) makeQr()

  // omarchy-shell hotspot.qr show — open the popup straight on the QR code.
  ShellIpc {
    target: "hotspot.qr"
    function show(): void { root.showQr = true; root.open() }
  }

  Process {
    id: qrProc
    command: ["sh", "-c", "out=\"${XDG_RUNTIME_DIR:-/tmp}/hotspot-qr.svg\"; qrencode -t SVG -m 2 -s 6 -o \"$out\" -- \"$0\" && printf %s \"$out\"", root.qrPayload]
    stdout: StdioCollector {
      waitForEnd: true
      onStreamFinished: if (text !== "") root.qrSource = "file://" + text + "?" + Date.now()
    }
  }

  // Edits in progress; reset from the saved settings whenever the panel opens.
  property string draftSsid: ""
  property string draftPassword: ""
  readonly property bool dirty: draftSsid !== hs.ssid || draftPassword !== hs.password
  readonly property string draftError: draftSsid.length < 1 || draftSsid.length > 32 ? "Name must be 1–32 characters"
    : draftPassword.length < 8 || draftPassword.length > 63 ? "Password must be 8–63 characters"
    : /['\n]/.test(draftSsid + draftPassword) ? "No quotes or line breaks"
    : ""

  readonly property int clientCount: hs.clients ? hs.clients.length : 0

  function refresh() { if (!statusProc.running) statusProc.running = true }

  function run(args, doneMessage) {
    if (ctlProc.running) return
    busy = true
    message = ""
    ctlProc.doneMessage = doneMessage
    ctlProc.command = [home + "/.local/bin/hotspot-ctl"].concat(args)
    ctlProc.running = true
  }

  function resetDrafts() {
    draftSsid = hs.ssid
    draftPassword = hs.password
    revealed = false
  }

  function save() {
    if (!dirty || draftError !== "") return
    run(["set", draftSsid, draftPassword], hs.on ? "Saved. Hotspot restarted." : "Saved.")
  }

  function duration(s) {
    if (s < 60) return s + "s"
    if (s < 3600) return Math.floor(s / 60) + "m"
    return Math.floor(s / 3600) + "h " + Math.floor((s % 3600) / 60) + "m"
  }

  onOpenedChanged: if (opened) { refresh(); resetDrafts() }
  Component.onCompleted: refresh()

  Process {
    id: statusProc
    command: [root.home + "/.local/bin/hotspot-status"]
    stdout: StdioCollector {
      waitForEnd: true
      onStreamFinished: {
        try {
          const next = JSON.parse(text)
          const settingsChanged = next.ssid !== root.hs.ssid || next.password !== root.hs.password
          root.hs = next
          if (settingsChanged && !root.dirty) root.resetDrafts()
        } catch (e) {}
      }
    }
  }

  Process {
    id: ctlProc
    property string doneMessage: ""
    stderr: StdioCollector { id: ctlErr; waitForEnd: true }
    onExited: function(code) {
      root.busy = false
      if (code === 0) {
        root.message = doneMessage
        root.messageIsError = false
      } else {
        const err = ctlErr.text.trim()
        // 126/127: the password prompt was dismissed.
        root.message = err !== "" && code !== 126 && code !== 127 ? err : "Cancelled"
        root.messageIsError = true
      }
      root.refresh()
      messageTimer.restart()
    }
  }

  Timer { id: messageTimer; interval: 5000; onTriggered: root.message = "" }
  // Poll faster only when it matters: popup open, or devices may come and go.
  Timer { interval: root.opened ? 2000 : (root.hs.on ? 5000 : 20000); running: true; repeat: true; onTriggered: root.refresh() }

  MacBarButton {
    id: button
    anchors.fill: parent
    bar: root.bar
    icon: "antenna-radiowaves-left-right"
    label: root.hs.on && root.clientCount > 0 ? String(root.clientCount) : ""
    contentOpacity: root.hs.on ? 1 : 0.45
    active: root.opened
    tooltipText: root.hs.on
      ? root.hs.ssid + ": " + root.clientCount + (root.clientCount === 1 ? " device" : " devices")
      : "Hotspot off"
    onPressed: function(buttonCode) {
      if (buttonCode === Qt.RightButton) root.run(["toggle"], "")
      else root.toggle()
    }
  }

  KeyboardPanel {
    id: panel
    anchorItem: button
    owner: root
    bar: root.bar
    open: root.opened
    focusTarget: panel.loadedContent
    contentWidth: panel.fittedContentWidth(Style.space(360))
    contentHeight: panel.fittedContentHeight(panel.loadedContentHeight)

    content: PanelKeyCatcher {
      MacGlass {}
      implicitHeight: column.implicitHeight
      anchors.fill: parent
      blocked: ssidField.activeFocus || passwordField.activeFocus
      onCloseRequested: root.close()
      onTabRequested: function(direction) { root.switchPanel(direction) }

      Column {
        id: column
        x: Style.space(2)
        width: parent.width - Style.space(4)
        spacing: Style.space(12)

        // ---- Header: icon, name, status, on/off ------------------------
        Item {
          width: parent.width
          implicitHeight: Math.max(heroIcon.implicitHeight, heroLabels.implicitHeight, power.implicitHeight)

          Text {
            id: heroIcon
            anchors.left: parent.left
            anchors.verticalCenter: parent.verticalCenter
            text: "󰀂"
            color: root.foreground
            opacity: root.hs.on ? 1 : 0.5
            font.family: root.fontFamily
            font.pixelSize: Style.font.display
          }

          Column {
            id: heroLabels
            anchors.left: heroIcon.right
            anchors.leftMargin: Style.space(14)
            anchors.right: power.left
            anchors.rightMargin: Style.space(12)
            anchors.verticalCenter: parent.verticalCenter
            spacing: Style.space(2)

            Text {
              width: parent.width
              textFormat: Text.PlainText
              text: root.hs.ssid || "Hotspot"
              color: root.foreground
              font.family: root.fontFamily
              font.pixelSize: Style.font.subtitle
              font.bold: true
              elide: Text.ElideRight
            }
            Text {
              width: parent.width
              textFormat: Text.PlainText
              text: (root.busy ? "Working…"
                : root.hs.on ? "On · channel " + root.hs.channel + " · "
                    + root.clientCount + (root.clientCount === 1 ? " device" : " devices")
                : "Off")
              color: root.dim
              font.family: root.fontFamily
              font.pixelSize: Style.font.caption
              font.bold: true
              font.letterSpacing: 0
              elide: Text.ElideRight
            }
          }

          ToggleSwitch {
            id: power
            anchors.right: parent.right
            anchors.verticalCenter: parent.verticalCenter
            checked: root.hs.on
            busy: root.busy
            foreground: root.foreground
            onToggled: root.run([root.hs.on ? "off" : "on"], "")
          }
        }

        PanelSeparator { foreground: root.foreground }

        // ---- Settings ----------------------------------------------------
        Column {
          width: parent.width
          spacing: Style.space(6)

          Label { text: "Name" }
          TextField {
            id: ssidField
            width: parent.width
            text: root.draftSsid
            foreground: root.foreground
            maximumLength: 32
            onTextChanged: if (text !== root.draftSsid) root.draftSsid = text
            onAccepted: root.save()
            Keys.onEscapePressed: { root.resetDrafts(); focus = false }
          }

          Item { width: 1; height: Style.space(4) }

          Label { text: "Password" }
          Item {
            width: parent.width
            implicitHeight: passwordField.implicitHeight

            TextField {
              id: passwordField
              anchors.left: parent.left
              anchors.right: actions.left
              anchors.rightMargin: Style.space(6)
              text: root.draftPassword
              password: true
              revealed: root.revealed
              foreground: root.foreground
              font.family: "SF Pro Text"
              font.pixelSize: Style.font.body
              maximumLength: 63
              onTextChanged: if (text !== root.draftPassword) root.draftPassword = text
              onAccepted: root.save()
              Keys.onEscapePressed: { root.resetDrafts(); focus = false }
            }

            Row {
              id: actions
              anchors.right: parent.right
              anchors.verticalCenter: parent.verticalCenter
              spacing: Style.space(2)

              PanelActionButton {
                iconText: root.revealed ? "󰈉" : "󰈈"
                tooltipText: root.revealed ? "Hide password" : "Show password"
                foreground: root.foreground
                onClicked: root.revealed = !root.revealed
              }
              PanelActionButton {
                iconText: "󰆏"
                tooltipText: "Copy password"
                foreground: root.foreground
                onClicked: {
                  Quickshell.execDetached(["wl-copy", root.hs.password])
                  root.message = "Password copied"
                  root.messageIsError = false
                  messageTimer.restart()
                }
              }
              PanelActionButton {
                iconText: "󰐲"
                tooltipText: root.showQr ? "Hide QR code" : "Show a QR code to join"
                foreground: root.foreground
                onClicked: root.showQr = !root.showQr
              }
            }
          }

          Item { width: 1; height: Style.space(4) }

          RowLayout {
            width: parent.width
            spacing: Style.space(8)

            Text {
              Layout.fillWidth: true
              textFormat: Text.PlainText
              text: root.dirty && root.draftError !== "" ? root.draftError : root.message
              color: (root.dirty && root.draftError !== "") || root.messageIsError ? Commons.Color.urgent : root.dim
              font.family: root.fontFamily
              font.pixelSize: Style.font.caption
              wrapMode: Text.WordWrap
            }
            Button {
              visible: root.dirty
              text: "Revert"
              foreground: root.foreground
              onClicked: root.resetDrafts()
            }
            Button {
              text: root.hs.on ? "Save & restart" : "Save"
              bordered: true
              enabled: root.dirty && root.draftError === "" && !root.busy
              opacity: enabled ? 1 : 0.45
              foreground: root.foreground
              onClicked: root.save()
            }
          }

          // Point a phone camera at it to join: white card so any camera reads it.
          Rectangle {
            visible: root.showQr && root.qrSource !== ""
            anchors.horizontalCenter: parent.horizontalCenter
            width: Style.space(196); height: width
            radius: Style.space(14)
            color: "white"
            Image {
              anchors.centerIn: parent
              width: parent.width - Style.space(16); height: width
              source: root.qrSource
              sourceSize: Qt.size(width * 2, height * 2)
              smooth: false
              cache: false
            }
          }
          Text {
            visible: root.showQr && root.qrSource !== ""
            width: parent.width
            horizontalAlignment: Text.AlignHCenter
            textFormat: Text.PlainText
            text: "Scan with your phone's camera to join " + root.hs.ssid
            color: root.dim
            font.family: root.fontFamily
            font.pixelSize: Style.font.caption
          }
        }

        PanelSeparator { foreground: root.foreground }

        // ---- Connected devices ------------------------------------------
        Column {
          width: parent.width
          spacing: Style.space(6)

          Label { text: "Connected devices" }

          Text {
            visible: root.clientCount === 0
            textFormat: Text.PlainText
            text: root.hs.on ? "No devices connected" : "Hotspot is off"
            color: root.dim
            font.family: root.fontFamily
            font.pixelSize: Style.font.body
          }

          Repeater {
            model: root.hs.clients || []
            Item {
              required property var modelData
              width: parent.width
              implicitHeight: deviceLabels.implicitHeight + Style.space(4)

              Text {
                id: deviceIcon
                anchors.left: parent.left
                anchors.verticalCenter: parent.verticalCenter
                text: "󰟀"
                color: root.foreground
                font.family: root.fontFamily
                font.pixelSize: Style.font.icon
              }
              Column {
                id: deviceLabels
                anchors.left: deviceIcon.right
                anchors.leftMargin: Style.space(10)
                anchors.right: deviceMeta.left
                anchors.rightMargin: Style.space(8)
                anchors.verticalCenter: parent.verticalCenter
                Text {
                  width: parent.width
                  textFormat: Text.PlainText
                  text: modelData.name || "Unknown device"
                  color: root.foreground
                  font.family: root.fontFamily
                  font.pixelSize: Style.font.body
                  elide: Text.ElideRight
                }
                Text {
                  width: parent.width
                  textFormat: Text.PlainText
                  text: (modelData.ip ? modelData.ip + " · " : "") + modelData.mac
                  color: root.dim
                  font.family: root.fontFamily
                  font.pixelSize: Style.font.caption
                  elide: Text.ElideRight
                }
              }
              Text {
                id: deviceMeta
                anchors.right: parent.right
                anchors.verticalCenter: parent.verticalCenter
                textFormat: Text.PlainText
                text: (modelData.signal !== null ? modelData.signal + " dBm · " : "") + root.duration(modelData.seconds)
                color: root.dim
                font.family: root.fontFamily
                font.pixelSize: Style.font.caption
              }
            }
          }
        }
      }
    }
  }

  component Label: Text {
    textFormat: Text.PlainText
    color: root.dim
    font.family: root.fontFamily
    font.pixelSize: Style.font.caption
    font.bold: true
    font.letterSpacing: 0
  }
}
