import QtQuick
import QtQuick.Layouts
import qs.Commons
import qs.Ui
import "../js/format.js" as Fmt

// The week ledger, grouped by day, newest first. The window is closed on the
// SERVER (--since Monday 00:00 local), so the total is exact regardless of
// pagination and only the week travels.
ColumnLayout {
  id: root
  required property var panel
  readonly property var service: panel.service

  spacing: Style.spacing.lg

  RowLayout {
    Layout.fillWidth: true

    Text {
      Layout.fillWidth: true
      text: qsTr("This week")
      font.family: Style.font.family
      font.pixelSize: Style.font.bodySmall
      font.weight: Font.DemiBold
      color: Color.foreground
    }

    Text {
      text: Fmt.durationHM(root.service.weekTotalMs)
      font.family: Style.font.family
      font.pixelSize: Style.font.bodySmall
      color: Color.accent
    }
  }

  Text {
    Layout.fillWidth: true
    visible: root.service.days.length === 0
    text: qsTr("Nothing tracked yet this week.")
    font.family: Style.font.family
    font.pixelSize: Style.font.caption
    color: Qt.darker(Color.foreground, 1.6)
  }

  // Bounded height with its own scroll: a heavy week would otherwise grow the
  // popout past the screen, and a bar panel that runs off the display cannot
  // be scrolled back into view.
  Flickable {
    Layout.fillWidth: true
    visible: root.service.days.length > 0
    implicitHeight: Math.min(days.implicitHeight, Style.space(260))
    contentHeight: days.implicitHeight
    clip: true
    boundsBehavior: Flickable.StopAtBounds

    ColumnLayout {
      id: days
      width: parent.width
      spacing: Style.spacing.md

      Repeater {
        model: root.service.days

        delegate: ColumnLayout {
          id: dayGroup
          required property var modelData
          Layout.fillWidth: true
          spacing: Style.spacing.xxs

          RowLayout {
            Layout.fillWidth: true
            Layout.topMargin: Style.spacing.sm

            Text {
              Layout.fillWidth: true
              text: Fmt.calendarDate(dayGroup.modelData.key, root.service.tzOffsetMinutes)
                      .toLocaleDateString(Qt.locale(), "ddd, d MMM")
              font.family: Style.font.family
              font.pixelSize: Style.font.caption
              font.weight: Font.DemiBold
              color: Qt.darker(Color.foreground, 1.5)
            }

            Text {
              text: Fmt.durationHM(dayGroup.modelData.totalMs)
              font.family: Style.font.family
              font.pixelSize: Style.font.caption
              color: Qt.darker(Color.foreground, 1.5)
            }
          }

          Repeater {
            model: dayGroup.modelData.entries

            delegate: PontoEntryRow {
              required property var modelData
              Layout.fillWidth: true
              panel: root.panel
              entry: modelData
            }
          }
        }
      }
    }
  }
}
