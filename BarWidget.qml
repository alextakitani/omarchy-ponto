import QtQuick
import Quickshell
import Quickshell.Io
import qs.Commons
import qs.Ui
import "js/config.js" as Cfg
import "js/format.js" as Fmt

// Bar face: a state glyph, the elapsed time, and — optionally — what is being
// worked on.
//
// No seconds here. A status bar that repaints every second for a digit nobody
// reads is a cost with no reader; the seconds live in the panel, where the
// running clock is the point.
BarWidget {
  id: root
  moduleName: "takitani.ponto"

  readonly property var cfg: Cfg.normalize(root.settings)

  // --- panel plumbing ------------------------------------------------------
  // The bar treats a widget as panel-capable only when it exposes
  // opened/open()/close(); popout switching additionally wants
  // closeForPopoutSwitch/popoutSwitchClosing. Forward all of them.

  function injectPanel() {
    var target = panelLoader.item
    if (!target) return
    if ("bar" in target) target.bar = root.bar
    // Hand over a COPY: QML compares object identity for `var` properties, so
    // re-assigning the same reference would not re-evaluate anything reading it.
    if ("settings" in target)
      target.settings = JSON.parse(JSON.stringify(root.settings || ({})))
    if ("hostWidget" in target) target.hostWidget = root
    // Anchor on a marker pinned to the widget's edge, not on the button: the
    // label's width changes as the timer ticks, which would slide a
    // button-anchored panel sideways under the cursor mid-click.
    if ("anchorItem" in target) target.anchorItem = anchorMarker
  }

  readonly property bool opened: panelLoader.item ? panelLoader.item.opened === true : false
  readonly property bool popoutSwitchClosing: panelLoader.item ? panelLoader.item.popoutSwitchClosing === true : false

  function open() { if (panelLoader.item && panelLoader.item.openFromHotkey) panelLoader.item.openFromHotkey() }
  function close() { if (panelLoader.item && panelLoader.item.close) panelLoader.item.close() }
  function closeForPopoutSwitch() { if (panelLoader.item) panelLoader.item.closeForPopoutSwitch() }
  function togglePanel() { if (panelLoader.item && panelLoader.item.toggle) panelLoader.item.toggle() }

  // Toggling the timer is a bar-wide action: broadcast() so it runs once per
  // module rather than once per monitor.
  function toggleTimer() { if (service) service.toggle() }

  // The shell assigns `settings` before the Loader has produced an item, so a
  // one-shot inject on change is lost. injectPanel() is idempotent and runs on
  // both signals.
  onBarChanged: injectPanel()
  onSettingsChanged: injectPanel()

  Loader {
    id: panelLoader
    active: true
    source: Qt.resolvedUrl("Panel.qml")
    visible: false
    onLoaded: {
      root.injectPanel()
      Qt.callLater(root.injectPanel)
    }
  }

  readonly property var panel: panelLoader.item
  readonly property var service: panel ? panel.service : null

  readonly property bool running: service ? service.running === true : false
  readonly property bool needsSetup: service ? (service.cliMissing || !service.authOk) : false

  // --- IPC -----------------------------------------------------------------
  // So a Hyprland keybinding can toggle the timer without opening the panel —
  // the desktop equivalent of the extension's Ctrl+Shift+Space:
  //
  //   bind = SUPER SHIFT, T, global, quickshell:takitani.ponto.toggle
  IpcHandler {
    target: "takitani.ponto"

    function toggle(): void { root.broadcast("toggleTimer") }
    function panel(): void { root.broadcast("togglePanel") }
    function status(): string {
      if (!root.service) return "unavailable"
      return root.service.running ? Fmt.elapsedClock(root.service.elapsedMs) : "idle"
    }
  }

  // --- face ----------------------------------------------------------------

  readonly property string glyph: needsSetup ? "!" : (running ? "▶" : "■")

  readonly property string label: {
    if (!service) return ""
    if (service.cliMissing) return qsTr("no CLI")
    if (!service.authOk) return qsTr("sign in")
    if (!service.running) {
      // Idle still carries today's total, so the bar answers "have I tracked
      // anything today?" without a click — the question that actually recurs.
      var today = service.todayTotalMs
      return today > 0 ? Fmt.durationHM(today) : qsTr("idle")
    }

    var parts = [Fmt.elapsedShort(service.elapsedMs)]
    if (service.timers.length > 1) parts.push("+" + (service.timers.length - 1))
    var entry = service.timerEntry
    if (cfg.showProject && entry && entry.project && entry.project.name)
      parts.push(Cfg.elide(entry.project.name, Math.round(cfg.maxLabelChars / 2)))
    if (cfg.showDescription && entry && entry.description)
      parts.push(Cfg.elide(entry.description, cfg.maxLabelChars))
    return parts.join("  ")
  }

  readonly property string faceText: glyph + "  " + label

  // Size from the measured label, NOT from the button: the button fills this
  // item, so deriving the parent's size from it makes the widget collapse to
  // zero width — invisible, with nothing logged.
  implicitWidth: root.vertical ? barSize : Math.max(12, metrics.width + 17)
  implicitHeight: root.vertical ? Math.max(12, metrics.height + 8) : barSize

  TextMetrics {
    id: metrics
    font.family: root.bar ? root.bar.fontFamily : Style.font.family
    font.pixelSize: Style.font.body
    text: root.faceText
  }

  WidgetButton {
    anchors.fill: parent
    bar: root.bar
    text: root.faceText
    // Running is the state worth colouring; idle stays in the bar's own ink so
    // a stopped timer does not compete for attention.
    foreground: root.needsSetup ? Color.urgent
              : (root.running ? Color.accent
                              : (root.bar ? root.bar.barForeground : Color.foreground))
    // WidgetButton already accepts left/right/middle and reports which one,
    // so the panel and the quick toggle share one surface: left opens the
    // panel, middle starts or stops without opening anything.
    onPressed: function (button) {
      if (button === Qt.MiddleButton) root.toggleTimer()
      else root.togglePanel()
    }
    tooltipText: {
      if (!root.service) return qsTr("Ponto")
      if (root.service.cliMissing) return qsTr("The ponto CLI was not found in PATH")
      if (!root.service.authOk) return qsTr("Not signed in — run: ponto auth login TOKEN")
      var today = qsTr("Today: %1").arg(Fmt.durationHM(root.service.todayTotalMs))
      if (!root.service.running) return today + "\n" + qsTr("No timer running · click for the panel, middle click to start")
      var entry = root.service.timerEntry
      return (entry && entry.description ? entry.description : qsTr("No description"))
             + "\n" + Fmt.elapsedClock(root.service.elapsedMs)
             + "\n" + today
             + (root.service.timers.length > 1
                ? "\n" + qsTr("%1 timers running · middle click stops this one").arg(root.service.timers.length)
                : "\n" + qsTr("Middle click to stop"))
    }
  }

  Item {
    id: anchorMarker
    width: 1
    height: 1
    anchors.right: parent.right
    anchors.verticalCenter: parent.verticalCenter
  }
}
