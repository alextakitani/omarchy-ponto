#!/usr/bin/env bash
# Loads every QML component against the REAL Omarchy shell modules, so a typo in
# a Style/Color token or a signal that does not exist fails here instead of
# rendering an empty bar slot with nothing logged.
#
# The shell tree is copied to a temp dir because `qs.*` imports resolve relative
# to the config root; there is no include-path flag.
set -uo pipefail

SHELL_SRC=${OMARCHY_SHELL:-/usr/share/omarchy/shell}
PLUGIN_DIR=$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)

command -v qs >/dev/null || { echo "SKIP: quickshell (qs) not installed"; exit 0; }
[[ -d $SHELL_SRC ]] || { echo "SKIP: omarchy shell not found at $SHELL_SRC"; exit 0; }

WORK=$(mktemp -d) || exit 1
trap 'rm -rf "$WORK"' EXIT
cp -r "$SHELL_SRC"/* "$WORK"/ 2>/dev/null
rm -f "$WORK/shell.qml"
cp -r "$PLUGIN_DIR" "$WORK/pontoplugin"
rm -rf "$WORK/pontoplugin/tests" "$WORK/pontoplugin/.git"

cat > "$WORK/shell.qml" <<'QML'
import QtQuick
import Quickshell
import "pontoplugin" as Plugin
import "pontoplugin/components" as Sections

ShellRoot {
  Plugin.Service { id: svc }
  Plugin.BarWidget { id: widget }

  // The Panel builds its tabs behind a KeyboardPanel that needs a live bar, so
  // each tab is constructed directly against a stand-in panel object.
  QtObject {
    id: fakePanel
    property var service: svc
    property int tab: 0
    property string message: ""
    property var cfg: svc.cfg
    function flash(t) {}
    function writeSettings(c) {}
  }

  Item {
    Sections.PontoHeader   { panel: fakePanel }
    Sections.PontoSetup    { panel: fakePanel }
    Sections.PontoTabs     { panel: fakePanel }
    Sections.PontoTimer    { panel: fakePanel }
    Sections.PontoWeek     { panel: fakePanel }
    Sections.PontoLog      { panel: fakePanel }
    Sections.PontoSettings { panel: fakePanel }
    Sections.PontoTags     { panel: fakePanel }
    Sections.PontoEntryRow {
      panel: fakePanel
      entry: ({ id: 1, description: "Sample", started_at: "2026-08-27T09:00:00-03:00",
                ended_at: "2026-08-27T10:30:00-03:00", project: { name: "Ponto" } })
    }
  }

  Timer {
    interval: 2500; running: true
    onTriggered: { console.log("QMLLOAD_DONE face=" + widget.faceText); Qt.quit() }
  }
}
QML

OUT=$(cd "$WORK" && timeout 60 qs -p shell.qml 2>&1)

# Portal registration noise is environmental, not ours.
PROBLEMS=$(grep -E '(ERROR|WARN)' <<<"$OUT" | grep -v 'qt.qpa.services' || true)

if [[ -n $PROBLEMS ]]; then
  echo "QML load FAILED:"
  echo "$PROBLEMS"
  exit 1
fi

if ! grep -q QMLLOAD_DONE <<<"$OUT"; then
  echo "QML load FAILED: shell did not reach completion"
  echo "$OUT" | tail -20
  exit 1
fi

echo "QML load OK: $(grep -o 'QMLLOAD_DONE.*' <<<"$OUT")"
