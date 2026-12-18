import QtQuick
import Quickshell
import qs.Commons

// macOS Tahoe menu-bar extra, matching the omarchy-macos widgets: a rounded
// highlight pill (only while open), an SF Symbol (from ~/.config/omarchy/assets/macos-sf) or a
// fallback glyph, and an optional label in the macOS UI font. Extra content
// (e.g. a drawn battery) can be placed inside as children.
// The same file is copied into each abdullah.* plugin that uses it.
Item {
  id: b

  property var bar: null
  property string icon: ""        // SF Symbol file name without .svg
  property string glyph: ""       // Nerd Font fallback when no SF Symbol fits
  property string label: ""
  property bool labelFirst: false
  property string tooltipText: ""
  property bool active: false     // popup open
  property real iconSize: Style.space(15)
  property real contentOpacity: 1
  default property alias extra: extraHolder.children

  signal pressed(int button)

  readonly property string sfDir: "file://" + (Quickshell.env("XDG_CONFIG_HOME") || (Quickshell.env("HOME") + "/.config")) + "/omarchy/assets/macos-sf/"
  readonly property color fg: bar ? bar.barForeground : "white"
  readonly property bool containsMouse: ma.containsMouse

  implicitHeight: bar && bar.barSize ? bar.barSize : Style.space(28)
  implicitWidth: Math.max(Style.space(30), row.implicitWidth + Style.space(14))

  Rectangle {
    anchors.centerIn: parent
    width: parent.width - Style.space(2)
    height: Math.max(Style.space(20), parent.height - Style.space(6))
    radius: height / 2
    // macOS highlights a menu bar item only while its menu is open.
    color: b.active ? Qt.rgba(1, 1, 1, 0.22) : "transparent"
    border.width: b.active ? 1 : 0
    border.color: Qt.rgba(1, 1, 1, 0.32)
    Behavior on color { ColorAnimation { duration: Style.duration(120); easing.type: Easing.OutCubic } }
  }

  Row {
    id: row
    anchors.centerIn: parent
    spacing: Style.space(5)
    opacity: b.contentOpacity
    scale: ma.pressed ? 0.92 : 1
    Behavior on scale { NumberAnimation { duration: Style.duration(100); easing.type: Easing.OutCubic } }
    layoutDirection: b.labelFirst ? Qt.RightToLeft : Qt.LeftToRight

    Image {
      visible: b.icon !== ""
      anchors.verticalCenter: parent.verticalCenter
      width: b.iconSize; height: b.iconSize
      source: b.icon !== "" ? b.sfDir + b.icon + ".svg" : ""
      sourceSize: Qt.size(64, 64)
      fillMode: Image.PreserveAspectFit
      smooth: true; mipmap: true
    }
    Text {
      visible: b.icon === "" && b.glyph !== ""
      anchors.verticalCenter: parent.verticalCenter
      textFormat: Text.PlainText
      text: b.glyph
      color: b.fg
      font.family: Style.font.family
      font.pixelSize: Style.space(15)
    }
    Item {
      id: extraHolder
      visible: children.length > 0
      anchors.verticalCenter: parent.verticalCenter
      implicitWidth: childrenRect.width
      implicitHeight: childrenRect.height
      width: implicitWidth; height: implicitHeight
    }
    Text {
      visible: b.label !== ""
      anchors.verticalCenter: parent.verticalCenter
      textFormat: Text.PlainText
      text: b.label
      color: b.fg
      font.family: "SF Pro Text"
      font.pixelSize: Style.space(13)
      font.weight: Font.Medium
    }
  }

  MouseArea {
    id: ma
    anchors.fill: parent
    hoverEnabled: true
    cursorShape: Qt.PointingHandCursor
    acceptedButtons: Qt.LeftButton | Qt.RightButton | Qt.MiddleButton
    onEntered: if (b.bar && b.tooltipText !== "" && !b.active) b.bar.showTooltip(b, b.tooltipText)
    onExited: if (b.bar) b.bar.hideTooltip(b)
    onClicked: function(mouse) {
      if (b.bar) b.bar.hideTooltip(b)
      b.pressed(mouse.button)
    }
  }
}
