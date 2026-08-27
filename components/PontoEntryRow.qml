import QtQuick
import QtQuick.Layouts
import qs.Commons
import qs.Ui
import "../js/format.js" as Fmt

// One ledger row: time span, description, duration, and the two actions safe
// to expose here.
//
// Delete confirms IN PLACE. A modal dialog raised from a bar popout takes
// focus from the compositor and can strand the panel; the row turns into its
// own confirm strip instead.
Item {
  id: root
  required property var panel
  required property var entry
  readonly property var service: panel.service

  property bool confirming: false
  implicitHeight: layout.implicitHeight + Style.spacing.lg

  readonly property bool running: Fmt.isRunning(root.entry)

  Rectangle {
    anchors.fill: parent
    radius: Style.cornerRadius
    color: hover.hovered || root.confirming
      ? Qt.rgba(Color.foreground.r, Color.foreground.g, Color.foreground.b, 0.07)
      : "transparent"
  }
  HoverHandler { id: hover }

  RowLayout {
    id: layout
    anchors.fill: parent
    anchors.leftMargin: Style.spacing.md
    anchors.rightMargin: Style.spacing.md
    spacing: Style.spacing.lg
    visible: !root.confirming

    Text {
      text: Fmt.clockOf(root.entry.started_at, root.service.tzOffsetMinutes)
      font.family: Style.font.family
      font.pixelSize: Style.font.caption
      color: Qt.darker(Color.foreground, 1.6)
    }

    ColumnLayout {
      Layout.fillWidth: true
      spacing: 0

      Text {
        Layout.fillWidth: true
        text: root.entry.description && root.entry.description.length
              ? root.entry.description : qsTr("No description")
        elide: Text.ElideRight
        font.family: Style.font.family
        font.pixelSize: Style.font.bodySmall
        color: root.entry.description ? Color.foreground : Qt.darker(Color.foreground, 1.6)
      }

      Text {
        Layout.fillWidth: true
        visible: text.length > 0
        text: root.entry.project && root.entry.project.name ? root.entry.project.name : ""
        elide: Text.ElideRight
        font.family: Style.font.family
        font.pixelSize: Style.font.caption
        color: Qt.darker(Color.foreground, 1.6)
      }
    }

    Text {
      text: Fmt.durationHM(Fmt.entryDurationMs(root.entry, root.service.nowMs))
      font.family: Style.font.family
      font.pixelSize: Style.font.caption
      color: root.running ? Color.accent : Color.foreground
    }

    // Resume: duplicating a finished entry is the fastest way back into work
    // already described once.
    Text {
      visible: !root.running && hover.hovered
      text: "↻"
      font.family: Style.font.family
      font.pixelSize: Style.font.body
      color: Qt.darker(Color.foreground, 1.4)
      MouseArea {
        anchors.fill: parent
        cursorShape: Qt.PointingHandCursor
        onClicked: root.service.duplicateEntry(root.entry.id)
      }
    }

    Text {
      visible: hover.hovered
      text: "✕"
      font.family: Style.font.family
      font.pixelSize: Style.font.body
      color: Qt.darker(Color.foreground, 1.4)
      MouseArea {
        anchors.fill: parent
        cursorShape: Qt.PointingHandCursor
        onClicked: root.confirming = true
      }
    }
  }

  RowLayout {
    anchors.fill: parent
    anchors.leftMargin: Style.spacing.md
    anchors.rightMargin: Style.spacing.md
    spacing: Style.spacing.lg
    visible: root.confirming

    Text {
      Layout.fillWidth: true
      text: qsTr("Delete this entry?")
      elide: Text.ElideRight
      font.family: Style.font.family
      font.pixelSize: Style.font.caption
      color: Color.foreground
    }

    Text {
      text: qsTr("Delete")
      font.family: Style.font.family
      font.pixelSize: Style.font.caption
      font.weight: Font.DemiBold
      color: Color.urgent
      MouseArea {
        anchors.fill: parent
        cursorShape: Qt.PointingHandCursor
        onClicked: { root.confirming = false; root.service.deleteEntry(root.entry.id) }
      }
    }

    Text {
      text: qsTr("Cancel")
      font.family: Style.font.family
      font.pixelSize: Style.font.caption
      color: Qt.darker(Color.foreground, 1.6)
      MouseArea {
        anchors.fill: parent
        cursorShape: Qt.PointingHandCursor
        onClicked: root.confirming = false
      }
    }
  }
}
