import QtQuick
import Quickshell
import "../../" as Plugin

// Loads the plugin's own components against the real shell modules so QML
// construction errors surface as console output instead of a silent blank slot.
ShellRoot {
  Component.onCompleted: console.log("HARNESS: shell root up")

  Plugin.Service {
    id: svc
    Component.onCompleted: console.log("HARNESS: Service constructed, cfg.interval=" + svc.cfg.intervalMs)
  }

  Plugin.BarWidget {
    id: widget
    Component.onCompleted: console.log("HARNESS: BarWidget constructed, face='" + widget.faceText + "'")
  }

  Timer {
    interval: 2500; running: true
    onTriggered: { console.log("HARNESS: done face='" + widget.faceText + "'"); Qt.quit() }
  }
}
