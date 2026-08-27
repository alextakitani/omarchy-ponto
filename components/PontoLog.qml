import QtQuick
import QtQuick.Layouts
import qs.Commons
import qs.Ui
import "../js/format.js" as Fmt

// Log time you forgot to track: a finished entry, posted with both ends.
//
// The two ends are plain text fields rather than a calendar picker. That is a
// lot of surface for a field whose realistic use is nudging today's hours by a
// few minutes — and the text round-trips exactly, which a picker with its own
// timezone handling would not guarantee.
ColumnLayout {
  id: root
  required property var panel
  readonly property var service: panel.service

  spacing: Style.spacing.lg

  property string startText: ""
  property string endText: ""
  property string description: ""
  property var projectId: null
  property bool billable: false

  readonly property var tz: root.service.tzOffsetMinutes

  function seed() {
    var now = Date.now()
    root.startText = Fmt.toLocalInput(now - 3600000, root.tz)
    root.endText = Fmt.toLocalInput(now, root.tz)
  }
  // The zone can resolve after this tab was first built; reseed so the fields
  // show the user's wall clock rather than the machine's.
  onTzChanged: if (!root.description.length) root.seed()
  Component.onCompleted: seed()

  readonly property var parsedStart: Fmt.parseLocalInput(root.startText, root.tz)
  readonly property var parsedEnd: Fmt.parseLocalInput(root.endText, root.tz)

  // Validated before the button goes live, so an unparseable date can never
  // reach the CLI as "Invalid Date".
  readonly property string problem: {
    if (root.parsedStart === null) return qsTr("Start is not a valid date and time")
    if (root.parsedEnd === null) return qsTr("End is not a valid date and time")
    if (root.parsedEnd <= root.parsedStart) return qsTr("End must come after start")
    return ""
  }

  Text {
    Layout.fillWidth: true
    text: qsTr("Log time")
    font.family: Style.font.family
    font.pixelSize: Style.font.bodySmall
    font.weight: Font.DemiBold
    color: Color.foreground
  }

  TextField {
    Layout.fillWidth: true
    placeholderText: qsTr("What did you work on?")
    text: root.description
    onTextEdited: root.description = text
  }

  RowLayout {
    Layout.fillWidth: true
    spacing: Style.spacing.lg

    ColumnLayout {
      Layout.fillWidth: true
      spacing: Style.spacing.xs
      Text {
        text: qsTr("Start")
        font.family: Style.font.family
        font.pixelSize: Style.font.caption
        color: Qt.darker(Color.foreground, 1.6)
      }
      TextField {
        Layout.fillWidth: true
        placeholderText: "2026-08-27 09:00"
        text: root.startText
        onTextEdited: root.startText = text
      }
    }

    ColumnLayout {
      Layout.fillWidth: true
      spacing: Style.spacing.xs
      Text {
        text: qsTr("End")
        font.family: Style.font.family
        font.pixelSize: Style.font.caption
        color: Qt.darker(Color.foreground, 1.6)
      }
      TextField {
        Layout.fillWidth: true
        placeholderText: "2026-08-27 10:30"
        text: root.endText
        onTextEdited: root.endText = text
      }
    }
  }

  Dropdown {
    Layout.fillWidth: true
    label: qsTr("Project")
    options: {
      var out = [{ value: "", label: qsTr("No project") }]
      var list = root.service.projects
      for (var i = 0; i < list.length; i++)
        out.push({ value: String(list[i].id), label: list[i].name })
      return out
    }
    value: root.projectId === null ? "" : String(root.projectId)
    onChanged: function (v) { root.projectId = v === "" ? null : Number(v) }
  }

  Toggle {
    Layout.fillWidth: true
    label: qsTr("Billable")
    checked: root.billable
    onClicked: root.billable = !root.billable
  }

  Text {
    Layout.fillWidth: true
    text: root.problem.length ? root.problem
        : qsTr("Duration: %1").arg(Fmt.durationHM(root.parsedEnd - root.parsedStart))
    wrapMode: Text.WordWrap
    font.family: Style.font.family
    font.pixelSize: Style.font.caption
    color: root.problem.length ? Color.urgent : Qt.darker(Color.foreground, 1.5)
  }

  WidgetButton {
    Layout.fillWidth: true
    interactive: root.problem.length === 0
    text: qsTr("Log it")
    foreground: root.problem.length ? Qt.darker(Color.foreground, 2.0) : Color.accent
    onPressed: {
      if (root.problem.length) return
      root.service.createEntry({
        description: root.description,
        project_id: root.projectId,
        billable: root.billable,
        // ISO WITH offset: the CLI rejects a bare date, and a UTC stamp would
        // land the entry in the wrong local day.
        started_at: Fmt.isoWithOffset(root.parsedStart, root.tz),
        ended_at: Fmt.isoWithOffset(root.parsedEnd, root.tz)
      }, function (res) {
        if (!res.ok) return
        root.description = ""
        root.seed()
        root.panel.flash(qsTr("Logged"))
        root.panel.tab = 1        // show it landing in the week
      })
    }
  }
}
