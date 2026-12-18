import QtQuick
import qs.Commons
import qs.Ui

// macOS-style section heading: SF Pro, semibold, secondary colour, sentence
// case (Omarchy's strings arrive in ALL CAPS). The same file is copied into
// each abdullah.* plugin that uses it.
PanelSectionHeader {
  fontFamily: "SF Pro Text"
  font.bold: false
  font.weight: Font.DemiBold
  function sentenceCase() {
    var t = text
    if (t && t === t.toUpperCase() && /[A-Z]{2}/.test(t)) text = t.charAt(0) + t.slice(1).toLowerCase()
  }
  onTextChanged: sentenceCase()
  Component.onCompleted: sentenceCase()
}
