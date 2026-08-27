import QtQuick
import QtQuick.Layouts
import qs.Commons
import qs.Ui
import "../js/format.js" as Fmt

// The timer tab: the running clock and the controls that change it.
//
// The description field is deliberately NOT bound to the entry while it runs.
// The poll rewrites the entry every interval, and a bound field would overwrite
// what the user is typing mid-word — the bug the extension had to fix by
// broadcasting only on real changes.
ColumnLayout {
  id: root
  required property var panel
  readonly property var service: panel.service

  spacing: Style.spacing.xl

  property string draftDescription: ""
  property var draftProjectId: undefined
  property var draftTaskId: null
  property var draftTagIds: []
  property bool draftBillable: false

  // Dropdown speaks strings. "" is the null option, so a real id never
  // collides with it.
  function idToValue(id) { return (id === null || id === undefined) ? "" : String(id) }
  function valueToId(v) { return (v === "" || v === undefined) ? null : Number(v) }

  // Adopt the running entry's values ONCE per entry, not on every poll.
  property var adoptedId: null
  function adopt() {
    var entry = root.service.timerEntry
    var id = entry ? entry.id : null
    if (id === root.adoptedId) return
    root.adoptedId = id
    if (!entry) return
    root.draftDescription = entry.description || ""
    root.draftProjectId = entry.project_id === undefined ? null : entry.project_id
    root.draftTaskId = entry.task_id === undefined ? null : entry.task_id
    root.draftBillable = entry.billable === true
    var ids = []
    var tags = entry.tags || []
    for (var i = 0; i < tags.length; i++) ids.push(tags[i].id === undefined ? tags[i] : tags[i].id)
    root.draftTagIds = ids
    if (root.draftProjectId) root.service.loadTasks(root.draftProjectId)
  }
  Connections {
    target: root.service
    function onTimerEntryChanged() { root.adopt() }
  }
  Component.onCompleted: adopt()

  // --- clock ---------------------------------------------------------------

  RowLayout {
    Layout.fillWidth: true
    spacing: Style.spacing.xl

    Text {
      text: root.service.running ? Fmt.elapsedClock(root.service.elapsedMs) : "0:00:00"
      font.family: Style.font.family
      font.pixelSize: Style.font.display
      font.weight: Font.DemiBold
      color: root.service.running ? Color.accent : Qt.darker(Color.foreground, 1.6)
    }

    Item { Layout.fillWidth: true }

    ColumnLayout {
      spacing: 0
      Text {
        Layout.alignment: Qt.AlignRight
        text: qsTr("today")
        font.family: Style.font.family
        font.pixelSize: Style.font.caption
        color: Qt.darker(Color.foreground, 1.6)
      }
      Text {
        Layout.alignment: Qt.AlignRight
        text: Fmt.durationHM(root.service.todayTotalMs)
        font.family: Style.font.family
        font.pixelSize: Style.font.subtitle
        color: Color.foreground
      }
    }
  }

  // --- description ---------------------------------------------------------

  TextField {
    id: description
    Layout.fillWidth: true
    placeholderText: qsTr("What are you working on?")
    text: root.draftDescription
    onTextEdited: root.draftDescription = text
    // Committing while running edits the entry in place; while idle it just
    // seeds the next start.
    onAccepted: if (root.service.running && root.service.timerEntry)
      root.service.updateEntry(root.service.timerEntry.id, { description: root.draftDescription })
  }

  // --- project / task ------------------------------------------------------

  Dropdown {
    Layout.fillWidth: true
    label: qsTr("Project")
    // A leading "no project" choice, because none is a real, explicit answer
    // here rather than the absence of one.
    options: {
      var out = [{ value: "", label: qsTr("No project") }]
      var list = root.service.projects
      for (var i = 0; i < list.length; i++)
        out.push({ value: String(list[i].id), label: list[i].name })
      return out
    }
    value: root.idToValue(root.draftProjectId)
    onChanged: function (v) {
      var id = root.valueToId(v)
      if (id === root.draftProjectId) return
      root.draftProjectId = id
      root.draftTaskId = null
      root.service.loadTasks(id)
      if (root.service.running && root.service.timerEntry)
        root.service.updateEntry(root.service.timerEntry.id, { project_id: id, task_id: null })
    }
  }

  Dropdown {
    Layout.fillWidth: true
    label: qsTr("Task")
    enabled: root.draftProjectId !== null && root.draftProjectId !== undefined
    opacity: enabled ? 1 : 0.5
    options: {
      var out = [{ value: "", label: qsTr("No task") }]
      var list = root.service.tasks
      for (var i = 0; i < list.length; i++)
        out.push({ value: String(list[i].id), label: list[i].name })
      return out
    }
    value: root.idToValue(root.draftTaskId)
    onChanged: function (v) {
      var id = root.valueToId(v)
      if (id === root.draftTaskId) return
      root.draftTaskId = id
      if (root.service.running && root.service.timerEntry)
        root.service.updateEntry(root.service.timerEntry.id, { task_id: id })
    }
  }

  // --- tags + billable -----------------------------------------------------

  PontoTags {
    Layout.fillWidth: true
    panel: root.panel
    selected: root.draftTagIds
    onToggled: function (ids) {
      root.draftTagIds = ids
      if (root.service.running && root.service.timerEntry)
        root.service.updateEntry(root.service.timerEntry.id, { tag_ids: ids })
    }
  }

  Toggle {
    Layout.fillWidth: true
    label: qsTr("Billable")
    checked: root.draftBillable
    onClicked: {
      root.draftBillable = !root.draftBillable
      if (root.service.running && root.service.timerEntry)
        root.service.updateEntry(root.service.timerEntry.id, { billable: root.draftBillable })
    }
  }

  // --- action --------------------------------------------------------------

  WidgetButton {
    Layout.fillWidth: true
    interactive: !root.service.busy
    text: root.service.busy ? qsTr("…")
        : (root.service.running ? qsTr("Stop") : qsTr("Start"))
    foreground: root.service.running ? Color.urgent : Color.accent
    onPressed: {
      if (root.service.busy) return
      if (root.service.running) root.service.stopTimer()
      else root.service.startTimer({
        description: root.draftDescription,
        project_id: root.draftProjectId,
        task_id: root.draftTaskId,
        tag_ids: root.draftTagIds,
        billable: root.draftBillable
      })
    }
  }
}
