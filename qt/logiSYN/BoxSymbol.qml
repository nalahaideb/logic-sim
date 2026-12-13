import QtQuick
import QtQuick.Shapes

/**
 * @file BoxSymbol.qml
 * @brief Drawable: the symbol of a complex part (adder, mux, flip-flops, custom circuits...) as a solid
 *        block of dark gray molded plastic standing on the steel board, like the simple gates
 *        (GateSymbol.qml): a rounded rim lit on the upper-left and a soft shadow down-right. The block
 *        sits @c lead pixels in from the pins, joined to them by flat copper traces; the pin names, clock
 *        marks and title are in white on the block.
 *        Follows the part symbol contract in GateSymbol.qml.
 */
Item
{
    id: box
    required property Item part

    readonly property real lead: 10                   // copper trace, from a pin's edge to the block
    readonly property real inset: 6 + lead            // the pins are 6 px circles at the part's edges

    // flat copper traces from each pin (under its edge) to the block (under its edge)
    Repeater
    {
        model: part.inCount
        delegate: Rectangle
        {
            x: 3
            width: box.inset - 3 + 1
            height: 5
            y: part.pinY(index, part.inCount) - height / 2
            color: Theme.copper
            border.color: Theme.copperEdge
            border.width: 1
        }
    }
    Repeater
    {
        model: part.outCount
        delegate: Rectangle
        {
            x: box.width - box.inset - 1
            width: box.inset - 3 + 1
            height: 5
            y: part.pinY(index, part.outCount) - height / 2
            color: Theme.copper
            border.color: Theme.copperEdge
            border.width: 1
        }
    }

    // the plastic block
    Rectangle
    {
        id: block
        objectName: "partBlock"
        x: box.inset
        width: box.width - 2 * box.inset
        height: box.height
        radius: 3
        color: Theme.gatePlastic
        border.color: Theme.wireOutline
        border.width: 1

        PanelShadow { spread: 4; dx: 2; dy: 3; strength: 0.4 }
        MoldedPlastic { base: Theme.gatePlastic; bevel: 3; bevelStrength: 0.3; seed: 2 }

        // input names (CLK gets the edge-triggered triangle, with a bubble for falling edge)
        Repeater
        {
            model: part.spec.ins
            delegate: Item
            {
                readonly property bool isClock: modelData === "CLK"
                x: 0
                y: part.pinY(index, part.inCount) - 8
                width: block.width / 2
                height: 16

                Text
                {
                    visible: !parent.isClock
                    x: 6
                    anchors.verticalCenter: parent.verticalCenter
                    text: modelData
                    color: Theme.partInk
                    font.pixelSize: Theme.fontSmall
                }
                Rectangle
                {
                    visible: parent.isClock && part.spec.params.falling === true
                    x: 2; anchors.verticalCenter: parent.verticalCenter
                    width: 7; height: 7; radius: 3.5
                    color: "transparent"; border.color: Theme.partInk; border.width: 1.5
                }
                Shape
                {
                    visible: parent.isClock
                    x: part.spec.params.falling === true ? 10 : 2
                    y: 2
                    width: 10; height: 12
                    preferredRendererType: Shape.CurveRenderer
                    ShapePath
                    {
                        strokeColor: Theme.partInk
                        strokeWidth: 1.5
                        fillColor: "transparent"
                        startX: 0; startY: 0
                        PathLine { x: 10; y: 6 }
                        PathLine { x: 0; y: 12 }
                    }
                }
            }
        }
        // output names
        Repeater
        {
            model: part.spec.outs
            delegate: Text
            {
                x: block.width - 6 - width
                y: part.pinY(index, part.outCount) - height / 2
                text: modelData
                color: Theme.partInk
                font.pixelSize: Theme.fontSmall
            }
        }

        // the title, in the middle
        Text
        {
            objectName: "titleLabel"
            anchors.centerIn: parent
            text: part.spec.title
            color: Theme.partInk
            font.pixelSize: Theme.fontBody
            font.bold: true
        }
    }
}
