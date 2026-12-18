import QtQuick

Text {
    font.family: "Adwaita Sans"
    font.pixelSize: 14
    color: palette.windowText.hslLightness > 0.5 ? Qt.lighter(palette.windowText,1.08) : palette.windowText
    elide: Text.ElideRight
    verticalAlignment: Text.AlignVCenter
}
