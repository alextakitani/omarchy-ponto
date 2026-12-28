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

  // Drafting another timer while one runs: the form detaches from the running
  // entry, so the fields seed a start instead of editing what is on the clock.
  property bool composing: false
  readonly property var entry: composing ? null : service.timerEntry
  onEntryChanged: adopt()

  function compose() {
    root.composing = true
    root.draftDescription = ""
    root.draftProjectId = undefined
    root.draftTaskId = null
    root.draftTagIds = []
    root.draftBillable = false
  }

  // Adopt the running entry's values ONCE per entry, not on every poll.
  property var adoptedId: null
  function adopt() {
    var entry = root.entry
    var id = entry ? entry.id : null
    if (!root.service.timers.length) root.composing = false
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
  Component.onCompleted: adopt()

  // --- running timers -------------------------------------------------------
  // One chip per running timer plus "+": Ponto allows one per client.

  Flow {
    Layout.fillWidth: true
    spacing: Style.spacing.sm
    visible: root.service.timers.length > 0

    Repeater {
      model: root.service.timers.concat([null])

      delegate: Rectangle {
        id: chipBox
        required property var modelData
        readonly property bool on: chipBox.modelData ? (root.entry && root.entry.id === chipBox.modelData.id) === true
                                                     : root.composing

        implicitWidth: chip.width + Style.spacing.xxl
        implicitHeight: chip.implicitHeight + Style.spacing.lg
        radius: height / 2
        color: chipBox.on ? Color.accent
             : Qt.rgba(Color.foreground.r, Color.foreground.g, Color.foreground.b, 0.09)

        Text {
          id: chip
          anchors.centerIn: parent
          width: Math.min(implicitWidth, Style.space(150))
          elide: Text.ElideRight
          text: chipBox.modelData
            ? (root.service.projectName(chipBox.modelData) || chipBox.modelData.description || qsTr("No project"))
            : qsTr("+ new timer")
          font.family: Style.font.family
          font.pixelSize: Style.font.caption
          color: chipBox.on ? Color.background : Qt.darker(Color.foreground, 1.3)
        }

        MouseArea {
          anchors.fill: parent
          cursorShape: Qt.PointingHandCursor
          onClicked: {
            if (!chipBox.modelData) { root.compose(); return }
            root.composing = false
            root.service.selectTimer(chipBox.modelData.id)
          }
        }
      }
    }
  }

  // --- clock ---------------------------------------------------------------

  RowLayout {
    Layout.fillWidth: true
    spacing: Style.spacing.xl

    Text {
      text: root.entry ? Fmt.elapsedClock(root.service.elapsedMs) : "0:00:00"
      font.family: Style.font.family
      font.pixelSize: Style.font.display
      font.weight: Font.DemiBold
      color: root.entry ? Color.accent : Qt.darker(Color.foreground, 1.6)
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
    onAccepted: if (root.entry)
      root.service.updateEntry(root.entry.id, { description: root.draftDescription })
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
      if (root.entry)
        // Refused when the new project's client already has a timer running:
        // put the form back to what is really on the entry.
        root.service.updateEntry(root.entry.id, { project_id: id, task_id: null }, function (res) {
          if (!res.ok) { root.adoptedId = null; root.adopt() }
        })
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
      if (root.entry)
        root.service.updateEntry(root.entry.id, { task_id: id })
    }
  }

  // --- tags + billable -----------------------------------------------------

  PontoTags {
    Layout.fillWidth: true
    panel: root.panel
    selected: root.draftTagIds
    onToggled: function (ids) {
      root.draftTagIds = ids
      if (root.entry)
        root.service.updateEntry(root.entry.id, { tag_ids: ids })
    }
  }

  Toggle {
    Layout.fillWidth: true
    label: qsTr("Billable")
    checked: root.draftBillable
    onClicked: {
      root.draftBillable = !root.draftBillable
      if (root.entry)
        root.service.updateEntry(root.entry.id, { billable: root.draftBillable })
    }
  }

  // --- action --------------------------------------------------------------

  WidgetButton {
    Layout.fillWidth: true
    interactive: !root.service.busy
    text: root.service.busy ? qsTr("…")
        : (root.entry ? qsTr("Stop") : qsTr("Start"))
    foreground: root.entry ? Color.urgent : Color.accent
    onPressed: {
      if (root.service.busy) return
      if (root.entry) root.service.stopTimer()
      else root.service.startTimer({
        description: root.draftDescription,
        project_id: root.draftProjectId,
        task_id: root.draftTaskId,
        tag_ids: root.draftTagIds,
        billable: root.draftBillable
      }, function (res) { if (res.ok) root.composing = false })
    }
  }
}
