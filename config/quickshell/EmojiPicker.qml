import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Wayland

// Emoji picker (Super+; — the "." key on AZERTY). A grid of emoji only: type to
// filter (Unicode names are searched, but not shown), arrows move, Enter or a
// click picks one. The picked emoji is typed where the cursor is and copied to
// the clipboard; Esc closes.
PanelWindow {
    id: root

    signal closeRequested()

    readonly property int cell: 45
    readonly property int columns: 10
    readonly property int rows: 9
    readonly property int padding: 12
    readonly property int spacing: 10
    readonly property int searchHeight: 36
    property string query: ""

    readonly property var results: EmojiService.find(query)

    function pick(emoji) {
        if (!emoji)
            return;
        EmojiService.insert(emoji);
        root.closeRequested();
    }

    function page(delta) {
        if (grid.count === 0)
            return;
        const index = Math.max(0, Math.min(grid.count - 1, grid.currentIndex + delta * root.columns * root.rows));
        grid.currentIndex = index;
        grid.positionViewAtIndex(index, GridView.Contain);
    }

    screen: Util.focusedScreen
    anchors { top: true; bottom: true; left: true; right: true }
    exclusionMode: ExclusionMode.Ignore
    color: "transparent"
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.namespace: "qs-emoji"
    WlrLayershell.keyboardFocus: WlrKeyboardFocus.Exclusive

    MouseArea {
        anchors.fill: parent
        onClicked: root.closeRequested()
    }

    Card {
        width: 474
        height: 475
        anchors.centerIn: parent

        ColumnLayout {
            anchors.fill: parent
            anchors.margins: root.padding
            spacing: root.spacing

            // No labels: just the search icon and what's typed. Empty by default
            Rectangle {
                Layout.fillWidth: true
                implicitHeight: root.searchHeight
                color: Theme.bgAlt

                RowLayout {
                    anchors.fill: parent
                    anchors.leftMargin: 12
                    anchors.rightMargin: 12
                    spacing: 10

                    Icon {
                        text: "\uf002"
                        color: Theme.muted
                        font.pixelSize: Theme.fontSize
                    }

                    TextInput {
                        id: input

                        Layout.fillWidth: true
                        verticalAlignment: TextInput.AlignVCenter
                        color: Theme.fg
                        selectionColor: Theme.accent
                        selectedTextColor: Theme.bg
                        font.family: Theme.font
                        font.pixelSize: Theme.fontSize + 1
                        focus: true
                        clip: true

                        onTextChanged: {
                            root.query = text;
                            grid.currentIndex = 0;
                            grid.positionViewAtBeginning();
                        }

                        Keys.onPressed: event => {
                            switch (event.key) {
                            case Qt.Key_Escape:
                                root.closeRequested();
                                break;
                            case Qt.Key_Up:
                                grid.moveCurrentIndexUp();
                                break;
                            case Qt.Key_Down:
                                grid.moveCurrentIndexDown();
                                break;
                            case Qt.Key_PageUp:
                                root.page(-1);
                                break;
                            case Qt.Key_PageDown:
                                root.page(1);
                                break;
                            case Qt.Key_Left:
                            case Qt.Key_Right:
                                // Arrows move in the grid only when there's no text to edit
                                if (input.text !== "")
                                    return;
                                if (event.key === Qt.Key_Left)
                                    grid.moveCurrentIndexLeft();
                                else
                                    grid.moveCurrentIndexRight();
                                break;
                            case Qt.Key_Return:
                            case Qt.Key_Enter:
                                root.pick(root.results[grid.currentIndex]?.emoji ?? "");
                                break;
                            default:
                                return;
                            }
                            event.accepted = true;
                        }
                    }
                }
            }

            GridView {
                id: grid

                Layout.fillWidth: true
                Layout.fillHeight: true
                cellWidth: root.cell
                cellHeight: root.cell
                model: root.results
                clip: true
                boundsBehavior: Flickable.StopAtBounds
                focus: false

                delegate: Rectangle {
                    id: square

                    required property var modelData
                    required property int index

                    width: grid.cellWidth
                    height: grid.cellHeight
                    color: GridView.isCurrentItem ? Theme.bgAlt : "transparent"
                    border.width: GridView.isCurrentItem ? 1 : 0
                    border.color: Theme.accent

                    Text {
                        anchors.centerIn: parent
                        text: square.modelData.emoji
                        font.family: Theme.font
                        font.pixelSize: 26
                    }

                    MouseArea {
                        anchors.fill: parent
                        hoverEnabled: true
                        onEntered: grid.currentIndex = square.index
                        onClicked: root.pick(square.modelData.emoji)
                    }
                }
            }
        }
    }

    Component.onCompleted: input.forceActiveFocus()
}
