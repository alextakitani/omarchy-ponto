import QtQuick
import QtQuick.Layouts
import Quickshell
import qs.Commons
import qs.Ui

// Shown instead of the tabs when the plugin cannot work: no `ponto` binary, or
// no credentials. It explains the one command that fixes it rather than
// offering a token field — the CLI owns the credential, and duplicating that
// entry point here would mean a second copy of the secret handling, which is
// exactly what talking to the CLI was meant to avoid.
ColumnLayout {
  id: root
  required property var panel
  readonly property var service: panel.service

  spacing: Style.spacing.xl

  Text {
    Layout.fillWidth: true
    text: root.service.cliMissing ? qsTr("The ponto CLI is not installed")
                                  : qsTr("Not signed in")
    font.family: Style.font.family
    font.pixelSize: Style.font.subtitle
    font.weight: Font.DemiBold
    color: Color.foreground
    wrapMode: Text.WordWrap
  }

  Text {
    Layout.fillWidth: true
    text: root.service.cliMissing
      ? qsTr("This widget drives the `ponto` command, which was not found in PATH. Install it, then check again.")
      : (root.service.lastHint.length
          ? root.service.lastHint
          : qsTr("Generate a token in the Ponto app under Preferences → Extension & CLI, then run the command below."))
    wrapMode: Text.WordWrap
    font.family: Style.font.family
    font.pixelSize: Style.font.caption
    color: Qt.darker(Color.foreground, 1.5)
  }

  // The command is selectable, not run for you: it takes a secret as an
  // argument, and a widget that asks for a token is exactly the habit a user
  // should not learn.
  Rectangle {
    Layout.fillWidth: true
    implicitHeight: cmd.implicitHeight + Style.spacing.xxl
    radius: Style.cornerRadius
    color: Qt.rgba(Color.foreground.r, Color.foreground.g, Color.foreground.b, 0.07)

    TextEdit {
      id: cmd
      anchors.fill: parent
      anchors.margins: Style.spacing.md
      readOnly: true
      selectByMouse: true
      wrapMode: TextEdit.WrapAnywhere
      text: root.service.cliMissing
        ? "git clone https://github.com/alextakitani/ponto-cli\ncd ponto-cli && make build\ninstall -m755 bin/ponto ~/.local/bin/ponto"
        : "ponto auth login YOUR_TOKEN"
      font.family: Style.font.family
      font.pixelSize: Style.font.caption
      color: Color.foreground
      selectionColor: Color.accent
    }
  }

  RowLayout {
    Layout.fillWidth: true
    spacing: Style.spacing.lg

    WidgetButton {
      text: qsTr("Copy")
      onPressed: { Quickshell.clipboardText = cmd.text; root.panel.flash(qsTr("Copied")) }
    }

    WidgetButton {
      text: qsTr("Check again")
      onPressed: root.service.refreshAll()
    }

    Item { Layout.fillWidth: true }
  }
}
