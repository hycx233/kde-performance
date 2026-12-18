pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Layouts

Rectangle {
    id: bar
    required property var labels
    required property int selected
    readonly property bool dark: palette.window.hslLightness < 0.5
    signal picked(int option)
    Layout.preferredWidth: labels.length * 80 + 6
    Layout.preferredHeight: 30
    color: palette.base; radius: 7
    Row {
        anchors.fill: parent; anchors.margins: 3
        Repeater {
            model: bar.labels
            delegate: Rectangle {
                id: optionButton
                required property int index
                required property string modelData
                height: parent.height; width: parent.width / bar.labels.length
                radius: 5
                readonly property bool checked: bar.selected === index
                color: checked ? Qt.alpha(palette.highlight,bar.dark ? 1 : 0.32)
                       : over.hovered ? Qt.alpha(palette.highlight,bar.dark ? 0.48 : 0.14) : "transparent"
                Type {
                    anchors.centerIn:parent; text:optionButton.modelData; font.pixelSize:12; font.bold:true
                    color: optionButton.checked && bar.dark ? palette.highlightedText : palette.text
                }
                HoverHandler { id: over; cursorShape:Qt.PointingHandCursor }
                TapHandler { onTapped: bar.picked(optionButton.index) }
                activeFocusOnTab: true
                border.width: activeFocus ? 1 : 0
                border.color: checked && bar.dark ? palette.highlightedText : palette.text
                Keys.onSpacePressed: bar.picked(index)
                Keys.onReturnPressed: bar.picked(index)
                Accessible.role: Accessible.RadioButton
                Accessible.name: modelData
                Accessible.checked: checked
                Accessible.onPressAction: bar.picked(index)
            }
        }
    }
}
