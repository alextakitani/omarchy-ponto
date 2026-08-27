import QtQuick
import QtQuick.Layouts
import qs.Commons
import qs.Ui

// Tag chips with inline creation. Creating from here matters: the moment you
// need a tag is while starting the timer, and bouncing to the app to make one
// is how entries end up untagged.
ColumnLayout {
  id: root
  required property var panel
  readonly property var service: panel.service

  property var selected: []
  signal toggled(var ids)

  spacing: Style.spacing.md

  function has(id) {
    var list = root.selected || []
    for (var i = 0; i < list.length; i++) if (list[i] === id) return true
    return false
  }

  function flip(id) {
    var next = []
    var list = root.selected || []
    var found = false
    for (var i = 0; i < list.length; i++) {
      if (list[i] === id) found = true
      else next.push(list[i])
    }
    if (!found) next.push(id)
    root.toggled(next)
  }

  RowLayout {
    Layout.fillWidth: true
    spacing: Style.spacing.md

    Text {
      text: qsTr("Tags")
      font.family: Style.font.family
      font.pixelSize: Style.font.caption
      color: Qt.darker(Color.foreground, 1.6)
    }

    Item { Layout.fillWidth: true }

    Text {
      text: adder.visible ? qsTr("cancel") : qsTr("+ new")
      font.family: Style.font.family
      font.pixelSize: Style.font.caption
      color: Color.accent
      MouseArea {
        anchors.fill: parent
        cursorShape: Qt.PointingHandCursor
        onClicked: { adder.visible = !adder.visible; if (adder.visible) adder.forceActiveFocus() }
      }
    }
  }

  TextField {
    id: adder
    Layout.fillWidth: true
    visible: false
    placeholderText: qsTr("New tag name")
    onAccepted: {
      var name = String(text).replace(/^\s+|\s+$/g, "")
      if (!name.length) return
      root.service.createTag(name, function (res) {
        // Select it immediately on success: a tag created and left unselected
        // is a tag the user has to click twice for.
        if (res.ok && res.data && res.data.id !== undefined) root.flip(res.data.id)
      })
      adder.text = ""
      adder.visible = false
    }
  }

  Flow {
    Layout.fillWidth: true
    spacing: Style.spacing.sm

    Repeater {
      model: root.service.tags

      delegate: Rectangle {
        id: chipBox
        required property var modelData
        readonly property bool on: root.has(chipBox.modelData.id)

        implicitWidth: chip.implicitWidth + Style.spacing.xxl
        implicitHeight: chip.implicitHeight + Style.spacing.lg
        radius: height / 2
        color: chipBox.on ? Color.accent
             : Qt.rgba(Color.foreground.r, Color.foreground.g, Color.foreground.b, 0.09)

        Text {
          id: chip
          anchors.centerIn: parent
          text: chipBox.modelData.name
          font.family: Style.font.family
          font.pixelSize: Style.font.caption
          color: chipBox.on ? Color.background : Qt.darker(Color.foreground, 1.3)
        }

        MouseArea {
          anchors.fill: parent
          cursorShape: Qt.PointingHandCursor
          onClicked: root.flip(chipBox.modelData.id)
        }
      }
    }
  }

  Text {
    visible: root.service.tags.length === 0
    text: qsTr("No tags yet")
    font.family: Style.font.family
    font.pixelSize: Style.font.caption
    color: Qt.darker(Color.foreground, 1.6)
  }
}
