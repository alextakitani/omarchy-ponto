import QtQuick
import QtQuick.Layouts
import qs.Commons
import qs.Ui

// Four tabs, marked by ink and an underline rather than a filled pill: at this
// size a filled background on one of four crowds the row and reads as a button
// waiting to be pressed.
RowLayout {
  id: root
  required property var panel
  spacing: Style.spacing.xxs

  Repeater {
    model: [qsTr("Timer"), qsTr("Week"), qsTr("Log"), qsTr("Settings")]

    delegate: Item {
      id: tab
      required property int index
      required property string modelData

      Layout.fillWidth: true
      implicitHeight: label.implicitHeight + Style.spacing.xl

      readonly property bool active: root.panel.tab === tab.index

      Text {
        id: label
        anchors.centerIn: parent
        text: tab.modelData
        font.family: Style.font.family
        font.pixelSize: Style.font.caption
        font.weight: tab.active ? Font.DemiBold : Font.Normal
        color: tab.active ? Color.accent : Qt.darker(Color.foreground, 1.6)
      }

      Rectangle {
        anchors.bottom: parent.bottom
        anchors.horizontalCenter: parent.horizontalCenter
        width: parent.width - Style.spacing.lg
        height: Style.spacing.hairline * 2
        radius: height / 2
        color: tab.active ? Color.accent : "transparent"
      }

      MouseArea {
        anchors.fill: parent
        cursorShape: Qt.PointingHandCursor
        onClicked: root.panel.tab = tab.index
      }
    }
  }
}
