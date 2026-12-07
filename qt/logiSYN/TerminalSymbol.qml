import QtQuick

/**
 * @file TerminalSymbol.qml
 * @brief Drawable: the symbol of an INPUT (switch) or OUTPUT (lamp): a box, lit when the 1-bit
 *        value is 1, with the caption ("a = 1", or "IN" / "OUT" in the palette).
 *        Follows the part symbol contract in GateSymbol.qml.
 */
Rectangle
{
    required property Item part

    radius: 4
    color: part.lit ? (part.kind === "INPUT" ? Theme.inputOn : Theme.outputOn) : Theme.partFill
    border.color: Theme.partStroke
    border.width: 2

    Text
    {
        anchors.centerIn: parent
        color: Theme.textStrong
        font.pixelSize: Theme.fontTitle
        font.bold: true
        text: part.caption
    }
}
