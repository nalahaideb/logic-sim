import QtQuick
import QtQuick.Shapes

/**
 * @file BoxSymbol.qml
 * @brief Drawable: the symbol of a complex part (adder, mux, flip-flops, custom circuits...):
 *        a labelled box with one label per pin and the title in the middle.
 *        Follows the part symbol contract in GateSymbol.qml.
 */
Rectangle
{
    required property Item part

    radius: 3
    color: Theme.partFill
    border.color: Theme.partStroke
    border.width: 2

    // input labels (CLK gets the edge-triggered triangle, with a bubble for falling edge)
    Repeater
    {
        model: part.spec.ins
        delegate: Item
        {
            readonly property bool isClock: modelData === "CLK"
            x: 0
            y: part.pinY(index, part.inCount) - 8
            width: part.width / 2
            height: 16

            Text
            {
                visible: !parent.isClock
                x: 12
                anchors.verticalCenter: parent.verticalCenter
                text: modelData
                color: Theme.partLabel
                font.pixelSize: Theme.fontSmall
            }
            Rectangle
            {
                visible: parent.isClock && part.spec.params.falling === true
                x: 7; anchors.verticalCenter: parent.verticalCenter
                width: 7; height: 7; radius: 3.5
                color: "transparent"; border.color: Theme.partLabel; border.width: 1.5
            }
            Shape
            {
                visible: parent.isClock
                x: part.spec.params.falling === true ? 15 : 8
                y: 2
                width: 10; height: 12
                preferredRendererType: Shape.CurveRenderer
                ShapePath
                {
                    strokeColor: Theme.partLabel
                    strokeWidth: 1.5
                    fillColor: "transparent"
                    startX: 0; startY: 0
                    PathLine { x: 10; y: 6 }
                    PathLine { x: 0; y: 12 }
                }
            }
        }
    }
    // output labels
    Repeater
    {
        model: part.spec.outs
        delegate: Text
        {
            x: part.width - 12 - width
            y: part.pinY(index, part.outCount) - height / 2
            text: modelData
            color: Theme.partLabel
            font.pixelSize: Theme.fontSmall
        }
    }
    Text
    {
        anchors.centerIn: parent
        text: part.spec.title
        color: Theme.textStrong; font.pixelSize: Theme.fontBody; font.bold: true
    }
}
