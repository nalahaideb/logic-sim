import QtQuick

/**
 * @file GateSymbol.qml
 * @brief Drawable: the symbol of a simple gate (AND ... BUF): leads, body, bubble, centred name.
 *
 * Part symbol contract (GateSymbol / BoxSymbol / TerminalSymbol, chosen in Theme.qml): the Part
 * loads it filling its own rectangle and passes itself as @c part; the symbol only draws and
 * reads the part's kind, spec, caption, lit and pinY(). Mouse handling and pins stay in the Part.
 */
Item
{
    required property Item part

    onWidthChanged: art.requestPaint()
    onHeightChanged: art.requestPaint()
    Connections
    {
        target: part
        function onKindChanged() { art.requestPaint() }
    }

    Canvas
    {
        id: art
        anchors.fill: parent

        onPaint:
        {
            var ctx = getContext("2d")
            ctx.clearRect(0, 0, width, height)

            var k = part.kind
            var w = width, h = height, mid = h / 2
            var single = (k === "NOT" || k === "BUF")
            var bubble = (k === "NAND" || k === "NOR" || k === "XNOR" || k === "NOT")
            var xorish = (k === "XOR" || k === "XNOR")
            var x0 = 6 + (xorish ? 6 : 0)
            var x1 = w - 6 - (bubble ? 8 : 0)
            var d = x1 - x0
            var ins = single ? [mid] : [h * 0.3, h * 0.7]

            ctx.lineWidth = 2
            ctx.lineJoin = "round"
            ctx.strokeStyle = Theme.partStroke
            ctx.fillStyle = Theme.partFill

            // pin leads (drawn first, the body covers their inner ends)
            ctx.beginPath()
            for (var i = 0; i < ins.length; ++i)
            {
                ctx.moveTo(0, ins[i])
                ctx.lineTo(x0 + 12, ins[i])
            }
            ctx.moveTo(x1, mid)
            ctx.lineTo(w, mid)
            ctx.stroke()

            // body
            ctx.beginPath()
            if (k === "AND" || k === "NAND")
            {
                var xm = x0 + d * 0.5
                var cx = xm + (x1 - xm) * 4 / 3
                ctx.moveTo(x0, 1)
                ctx.lineTo(xm, 1)
                ctx.bezierCurveTo(cx, 1, cx, h - 1, xm, h - 1)
                ctx.lineTo(x0, h - 1)
                ctx.closePath()
            }
            else if (single)
            {
                ctx.moveTo(x0, 2)
                ctx.lineTo(x1, mid)
                ctx.lineTo(x0, h - 2)
                ctx.closePath()
            }
            else // OR, NOR, XOR, XNOR
            {
                ctx.moveTo(x0, 1)
                ctx.bezierCurveTo(x0 + d * 0.5, 1, x0 + d * 0.8, h * 0.25, x1, mid)
                ctx.bezierCurveTo(x0 + d * 0.8, h * 0.75, x0 + d * 0.5, h - 1, x0, h - 1)
                ctx.quadraticCurveTo(x0 + d * 0.25, mid, x0, 1)
                ctx.closePath()
            }
            ctx.fill()
            ctx.stroke()

            // XOR / XNOR: extra curve behind the body
            if (xorish)
            {
                ctx.beginPath()
                ctx.moveTo(x0 - 6, 1)
                ctx.quadraticCurveTo(x0 - 6 + d * 0.25, mid, x0 - 6, h - 1)
                ctx.stroke()
            }

            // inversion bubble
            if (bubble)
            {
                ctx.beginPath()
                ctx.arc(x1 + 4, mid, 4, 0, 2 * Math.PI)
                ctx.fill()
                ctx.stroke()
            }
        }
    }

    // gate name, centred in the body (a Text so it stays sharp when zoomed).
    // Its box spans the body's interior: right of the pin leads (x >= 18) and left of where the
    // body gets too narrow for the text (the pointed OR tip, the triangle of NOT / BUF). The name
    // never shrinks below Theme.fontMin: the gate is made big enough for it instead (parts.js).
    Text
    {
        id: nameLabel
        objectName: "nameLabel"
        readonly property bool single: part.kind === "NOT" || part.kind === "BUF"
        readonly property bool orish: part.kind === "OR" || part.kind === "NOR" || part.kind === "XOR" || part.kind === "XNOR"
        readonly property bool xorish: part.kind === "XOR" || part.kind === "XNOR"
        readonly property bool bubble: part.kind === "NAND" || part.kind === "NOR" || part.kind === "XNOR" || part.kind === "NOT"
        // body geometry, as drawn by `art` above
        readonly property real bodyLeft: 6 + (xorish ? 6 : 0)
        readonly property real bodyRight: parent.width - 6 - (bubble ? 8 : 0)
        readonly property real bodyLength: bodyRight - bodyLeft
        // (OR family: 0.15 keeps the box inside the curved tip at the text's height, measured for
        // 11 px bold; the back curve bulges in by about 0.125 of the length at the middle)
        readonly property real boxLeft: Math.max(18, bodyLeft + (orish ? 8 : 4))
        readonly property real boxRight: single ? bodyLeft + bodyLength * 0.65
                                    : orish ? bodyRight - bodyLength * 0.15
                                    : bodyRight - 6
        x: boxLeft
        width: boxRight - boxLeft
        anchors.verticalCenter: parent.verticalCenter
        horizontalAlignment: Text.AlignHCenter
        text: part.kind
        color: Theme.partStroke
        font.pixelSize: Theme.fontTiny
        font.bold: true
    }
}
