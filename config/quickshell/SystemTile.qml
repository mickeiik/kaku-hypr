import QtQuick
import QtQuick.Layouts

// One box of the system panel: a title with a detail on its right (speed,
// temperature...), then its numbers and graph
Rectangle {
    id: root

    property string title
    property string detail: ""
    property color detailColor: Theme.muted
    default property alias content: column.data

    Layout.fillWidth: true
    Layout.fillHeight: true
    Layout.preferredWidth: 1 // equal widths side by side
    implicitHeight: column.implicitHeight + 20
    color: Theme.card

    ColumnLayout {
        id: column

        anchors.fill: parent
        anchors.margins: 10
        spacing: 6

        RowLayout {
            Layout.fillWidth: true

            Label {
                text: root.title
                color: Theme.muted
                font.pixelSize: Theme.fontSize - 3
                font.capitalization: Font.AllUppercase
                font.letterSpacing: 1
                Layout.fillWidth: true
            }
            Label {
                text: root.detail
                color: root.detailColor
                font.pixelSize: Theme.fontSize - 3
            }
        }
    }
}
