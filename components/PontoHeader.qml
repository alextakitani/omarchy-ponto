import QtQuick
import QtQuick.Layouts
import qs.Commons
import qs.Ui
import "../js/format.js" as Fmt

// Title row: what is running, and the week total. Always visible — including
// on the setup screen — so the panel always says whose data this is.
ColumnLayout {
  id: root
  required property var panel
  readonly property var service: panel.service

  spacing: Style.spacing.xs

  RowLayout {
    Layout.fillWidth: true
    spacing: Style.spacing.lg

    Text {
      text: "Ponto"
      font.family: Style.font.family
      font.pixelSize: Style.font.title
      font.weight: Font.DemiBold
      color: Color.foreground
    }

    Item { Layout.fillWidth: true }

    // The week total answers "am I on track?", so it earns permanent space;
    // the day total is one tab away.
    Text {
      visible: root.service.weekTotalMs > 0
      text: qsTr("week %1").arg(Fmt.durationHM(root.service.weekTotalMs))
      font.family: Style.font.family
      font.pixelSize: Style.font.caption
      color: Qt.darker(Color.foreground, 1.6)
    }
  }

  // Transient failures only. Auth and a missing CLI are states, handled by
  // PontoSetup, and never flashed here.
  Text {
    Layout.fillWidth: true
    visible: root.panel.message.length > 0
    text: root.panel.message
    wrapMode: Text.WordWrap
    font.family: Style.font.family
    font.pixelSize: Style.font.caption
    color: Color.urgent
  }
}
