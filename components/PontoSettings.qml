import QtQuick
import QtQuick.Layouts
import Quickshell
import qs.Commons
import qs.Ui

// Settings live here because a third-party plugin cannot declare a manifest
// `settingsForm` — that key is first-party only.
ColumnLayout {
  id: root
  required property var panel
  readonly property var service: panel.service
  readonly property var cfg: panel.cfg

  spacing: Style.spacing.xl

  Text {
    Layout.fillWidth: true
    text: qsTr("Settings")
    font.family: Style.font.family
    font.pixelSize: Style.font.bodySmall
    font.weight: Font.DemiBold
    color: Color.foreground
  }

  // --- bar face ---

  Toggle {
    Layout.fillWidth: true
    label: qsTr("Show description on the bar")
    checked: root.cfg.showDescription
    onClicked: root.panel.writeSettings({ showDescription: !root.cfg.showDescription })
  }

  Toggle {
    Layout.fillWidth: true
    label: qsTr("Show project on the bar")
    checked: root.cfg.showProject
    onClicked: root.panel.writeSettings({ showProject: !root.cfg.showProject })
  }

  // --- default project ---
  // Three genuinely different answers: the server's own default, an explicit
  // none, or a named project. "server" is a sentinel that never collides with
  // an id because ids stringify to digits.

  Dropdown {
    Layout.fillWidth: true
    label: qsTr("Default project for quick start")
    options: {
      var out = [{ value: "server", label: qsTr("Server default") },
                 { value: "", label: qsTr("No project") }]
      var list = root.service.projects
      for (var i = 0; i < list.length; i++)
        out.push({ value: String(list[i].id), label: list[i].name })
      return out
    }
    value: root.cfg.defaultProjectId === undefined ? "server"
         : (root.cfg.defaultProjectId === null ? "" : String(root.cfg.defaultProjectId))
    onChanged: function (v) {
      root.panel.writeSettings({
        defaultProjectId: v === "server" ? undefined : (v === "" ? null : Number(v))
      })
    }
  }

  // --- polling ---

  Dropdown {
    Layout.fillWidth: true
    label: qsTr("Refresh interval")
    options: [
      { value: "10000",  label: qsTr("10 seconds") },
      { value: "30000",  label: qsTr("30 seconds") },
      { value: "60000",  label: qsTr("1 minute") },
      { value: "300000", label: qsTr("5 minutes") }
    ]
    value: String(root.cfg.intervalMs)
    onChanged: function (v) { root.panel.writeSettings({ intervalMs: Number(v) }) }
  }

  Dropdown {
    Layout.fillWidth: true
    label: qsTr("Warn about a forgotten timer after")
    options: [
      { value: "0",  label: qsTr("Never") },
      { value: "2",  label: qsTr("2 hours") },
      { value: "4",  label: qsTr("4 hours") },
      { value: "9",  label: qsTr("9 hours") },
      { value: "12", label: qsTr("12 hours") }
    ]
    value: String(root.cfg.reminderHours)
    onChanged: function (v) { root.panel.writeSettings({ reminderHours: Number(v) }) }
  }

  // --- profile ---

  ColumnLayout {
    Layout.fillWidth: true
    spacing: Style.spacing.xs

    Text {
      text: qsTr("CLI profile")
      font.family: Style.font.family
      font.pixelSize: Style.font.caption
      color: Qt.darker(Color.foreground, 1.6)
    }

    TextField {
      Layout.fillWidth: true
      placeholderText: qsTr("active profile")
      text: root.cfg.profile
      onAccepted: root.panel.writeSettings({ profile: text })
    }

    Text {
      Layout.fillWidth: true
      text: qsTr("Leave empty to follow the profile selected with `ponto auth switch`.")
      wrapMode: Text.WordWrap
      font.family: Style.font.family
      font.pixelSize: Style.font.caption
      color: Qt.darker(Color.foreground, 1.6)
    }
  }

  // --- keybinding hint ---

  ColumnLayout {
    Layout.fillWidth: true
    spacing: Style.spacing.sm

    Text {
      text: qsTr("Global shortcut")
      font.family: Style.font.family
      font.pixelSize: Style.font.caption
      color: Qt.darker(Color.foreground, 1.6)
    }

    Rectangle {
      Layout.fillWidth: true
      implicitHeight: bind.implicitHeight + Style.spacing.xxl
      radius: Style.cornerRadius
      color: Qt.rgba(Color.foreground.r, Color.foreground.g, Color.foreground.b, 0.07)

      TextEdit {
        id: bind
        anchors.fill: parent
        anchors.margins: Style.spacing.md
        readOnly: true
        selectByMouse: true
        wrapMode: TextEdit.WrapAnywhere
        text: "bind = SUPER SHIFT, T, global, quickshell:takitani.ponto.toggle"
        font.family: Style.font.family
        font.pixelSize: Style.font.caption
        color: Color.foreground
        selectionColor: Color.accent
      }
    }

    WidgetButton {
      text: qsTr("Copy binding")
      onPressed: { Quickshell.clipboardText = bind.text; root.panel.flash(qsTr("Copied")) }
    }
  }
}
