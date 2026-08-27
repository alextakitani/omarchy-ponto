import QtQuick
import QtQuick.Layouts
import Quickshell
import qs.Commons
import qs.Ui
import "js/config.js" as Cfg
import "js/format.js" as Fmt
import "components" as Sections

// The control surface: timer, week ledger, manual entry, settings.
//
// Third-party plugins cannot declare a `settingsForm` (the manifest key is
// first-party only), so the settings a user needs live in a tab here. That is
// also the better shape — a profile you cannot switch is a plugin you cannot
// fix when it points at the wrong instance.
Item {
  id: root

  property QtObject bar: null
  property QtObject hostWidget: null
  property Item anchorItem: null
  property var settings: ({})

  readonly property int contentWidth: Style.space(400)
  readonly property var cfg: Cfg.normalize(settings)

  // The one owner of all server state. The bar widget reads it through here.
  Service {
    id: service
    settings: root.settings
    panelOpen: root.opened
    onActionFailed: function (what, error) { root.flash(error) }
  }
  readonly property alias service: service

  // Transient one-line feedback under the header. Errors that are STATES
  // (auth, missing CLI) are not flashed here — they replace the body.
  property string message: ""
  function flash(text) { root.message = String(text || ""); flashTimer.restart() }
  Timer { id: flashTimer; interval: 4000; onTriggered: root.message = "" }

  function writeSettings(changes) {
    var next = Cfg.toEntry(hostWidget ? hostWidget.moduleName : "takitani.ponto", cfg)
    for (var k in changes) next[k] = changes[k]
    // Update the local copy first so the UI does not wait for the shell.json
    // round trip to come back.
    root.settings = next
    if (bar && bar.shell && typeof bar.shell.updateEntryInline === "function")
      bar.shell.updateEntryInline(next.id, next)
  }

  // --- open/close contract -------------------------------------------------

  readonly property bool opened: panel ? panel.open === true : false
  readonly property bool popoutSwitchClosing: panel ? panel.popoutSwitchClosing === true : false
  readonly property var panel: panelHost.item

  function toggle() { if (panel) panel.open = !panel.open }
  function openFromHotkey() { if (panel) panel.open = true }
  function close() { if (panel) panel.open = false }
  function closeForPopoutSwitch() {
    if (!panel) return
    panel.popoutSwitchClosing = true
    panel.open = false
    panel.popoutSwitchClosing = false
  }

  property int tab: 0            // 0 timer · 1 week · 2 log · 3 settings

  // Panel-only data costs nothing while the panel is shut.
  onOpenedChanged: {
    if (!opened) return
    service.refreshTimer()
    service.loadWeek()
    if (!service.projects.length) service.loadCatalog()
  }

  // KeyboardPanel declares anchorItem and bar as REQUIRED, and the bar injects
  // both AFTER this component is constructed. A required property bound to
  // null fails construction SILENTLY — taking the whole Panel with it while
  // the host Loader still reports Ready. Defer until both inputs exist.
  Loader {
    id: panelHost
    active: root.anchorItem !== null && root.bar !== null
    sourceComponent: Component {
      KeyboardPanel {
        id: keyPanel
        anchorItem: root.anchorItem
        owner: root.hostWidget
        bar: root.bar
        contentWidth: root.contentWidth
        // implicitHeight is ignored for a ColumnLayout child; without an
        // explicit content height the card collapses to a sliver. Include the
        // card's own padding on both sides or the last row falls outside the
        // border.
        contentHeight: body.implicitHeight + padding * 2

        ColumnLayout {
          id: body
          width: parent.width
          spacing: Style.spacing.xxl

          Sections.PontoHeader {
            Layout.fillWidth: true
            panel: root
          }

          // A missing binary or a missing login is not something the tabs can
          // work around, so they replace the body entirely rather than letting
          // the user press buttons that cannot succeed.
          Sections.PontoSetup {
            Layout.fillWidth: true
            panel: root
            visible: service.cliMissing || !service.authOk
          }

          Sections.PontoTabs {
            Layout.fillWidth: true
            panel: root
            visible: !service.cliMissing && service.authOk
          }

          Sections.PontoTimer {
            Layout.fillWidth: true
            panel: root
            visible: !service.cliMissing && service.authOk && root.tab === 0
          }

          Sections.PontoWeek {
            Layout.fillWidth: true
            panel: root
            visible: !service.cliMissing && service.authOk && root.tab === 1
          }

          Sections.PontoLog {
            Layout.fillWidth: true
            panel: root
            visible: !service.cliMissing && service.authOk && root.tab === 2
          }

          Sections.PontoSettings {
            Layout.fillWidth: true
            panel: root
            visible: !service.cliMissing && service.authOk && root.tab === 3
          }
        }
      }
    }
  }
}
