import QtQuick
import QtQuick.Shapes

/**
 * @file Part.qml
 * @brief One placed part (or palette icon): symbol, name, selection ring, mouse handling and pins.
 *        Pins come from sandbox.partSpec(kind, params), in the core's pin order.
 */

Item
{
    id: g
    /// The Sandbox window this belongs to (all state and functions live there).
    required property var sandbox

    property string kind: "AND"
    property var params: ({})        // per-part settings, see defaultParams() / setParams()
    property bool preview: false     // true for the icons in the palette
    property real value: 0           // INPUT only: 0 / 1, or the bus value (0 .. 2^bits - 1)
    property string level: "?"       // OUTPUT only: "0", "1", "X"... set by sandbox.setOutputs()
    property string label: ""        // INPUT / OUTPUT only
    property int gateId: -1
    readonly property var spec: sandbox.partSpec(kind, params)
    readonly property bool isTerminal: spec.terminal === true
    readonly property bool isBox: spec.box === true      // complex parts: labelled box
    readonly property int inCount: spec.ins.length
    readonly property int outCount: spec.outs.length
    // pins can change only with settings (bits, SET/RESET, ...) or a custom circuit edit
    // (INPUT / OUTPUT only change their pin's width, never the pin count)
    readonly property bool resizable: kind === "CUSTOM" || (!isTerminal && Object.keys(sandbox.defaultParams(kind)).length > 0)
    readonly property int bits: spec.params.bits || 1     // INPUT / OUTPUT width
    readonly property bool lit: !preview && bits === 1 && (kind === "INPUT" ? value !== 0 : level === "1")
    readonly property string caption: preview ? (kind === "INPUT" ? "IN" : "OUT")
                                              : label + " = " + (kind === "INPUT" ? String(value)
                                                                 : bits === 1 ? level : sandbox.decimalOf(level))
    property alias pinRepeater: pins

    width: spec.width
    height: spec.height

    /**
     * @brief Y of pin @p i of @p n on one side, shared by the pins and the box labels.
     *
     * Boxes spread their pins evenly; simple gates keep their pins at 30% / 70% (one pin: 50%),
     * where the drawn leads are.
     */
    function pinY(i, n)
    {
        if (isBox)
            return (i + 1) * height / (n + 1)
        return n === 1 ? height / 2 : (i === 0 ? height * 0.3 : height * 0.7)
    }

    onKindChanged: art.requestPaint()
    onXChanged: sandbox.partMoved()
    onYChanged: sandbox.partMoved()

    // complex part symbol: labelled box, one label per pin
    Rectangle
    {
        anchors.fill: parent
        visible: g.isBox
        radius: 3
        color: "#3b4252"
        border.color: "#e6edf3"
        border.width: 2

        // input labels (CLK gets the edge-triggered triangle, with a bubble for falling edge)
        Repeater
        {
            model: g.isBox ? g.spec.ins : []
            delegate: Item
            {
                readonly property bool isClock: modelData === "CLK"
                x: 0
                y: g.pinY(index, g.inCount) - 8
                width: g.width / 2
                height: 16

                Text
                {
                    visible: !parent.isClock
                    x: 12
                    anchors.verticalCenter: parent.verticalCenter
                    text: modelData
                    color: "#c9d1d9"
                    font.pixelSize: 11
                }
                Rectangle
                {
                    visible: parent.isClock && g.spec.params.falling === true
                    x: 7; anchors.verticalCenter: parent.verticalCenter
                    width: 7; height: 7; radius: 3.5
                    color: "transparent"; border.color: "#c9d1d9"; border.width: 1.5
                }
                Shape
                {
                    visible: parent.isClock
                    x: g.spec.params.falling === true ? 15 : 8
                    y: 2
                    width: 10; height: 12
                    preferredRendererType: Shape.CurveRenderer
                    ShapePath
                    {
                        strokeColor: "#c9d1d9"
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
            model: g.isBox ? g.spec.outs : []
            delegate: Text
            {
                x: g.width - 12 - width
                y: g.pinY(index, g.outCount) - height / 2
                text: modelData
                color: "#c9d1d9"
                font.pixelSize: 11
            }
        }
        Text
        {
            anchors.centerIn: parent
            text: g.spec.title
            color: "white"; font.pixelSize: 12; font.bold: true
        }
    }

    // simple gate symbol
    Canvas
    {
        id: art
        anchors.fill: parent
        visible: !g.isTerminal && !g.isBox

        onPaint:
        {
            var ctx = getContext("2d")
            ctx.clearRect(0, 0, width, height)

            var k = g.kind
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
            ctx.strokeStyle = "#e6edf3"
            ctx.fillStyle = "#3b4252"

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

    // simple gate name, centred in the body (a Text so it stays sharp when zoomed).
    // Its box spans the body's interior: right of the pin leads (x >= 18) and left of where the
    // body gets too narrow for the text (the pointed OR tip, the triangle of NOT / BUF); a name
    // that doesn't fit shrinks (HorizontalFit) instead of running into the pins.
    Text
    {
        id: nameLabel
        objectName: "nameLabel"
        visible: !g.isTerminal && !g.isBox
        readonly property bool single: g.kind === "NOT" || g.kind === "BUF"
        readonly property bool orish: g.kind === "OR" || g.kind === "NOR" || g.kind === "XOR" || g.kind === "XNOR"
        readonly property bool xorish: g.kind === "XOR" || g.kind === "XNOR"
        readonly property bool bubble: g.kind === "NAND" || g.kind === "NOR" || g.kind === "XNOR" || g.kind === "NOT"
        // body geometry, as drawn by `art` above
        readonly property real bodyLeft: 6 + (xorish ? 6 : 0)
        readonly property real bodyRight: g.width - 6 - (bubble ? 8 : 0)
        readonly property real bodyLength: bodyRight - bodyLeft
        readonly property real boxLeft: Math.max(18, bodyLeft + (orish ? 10 : 4))
        readonly property real boxRight: single ? bodyLeft + bodyLength * 0.65
                                    : orish ? bodyRight - bodyLength * 0.25
                                    : bodyRight - 6
        x: boxLeft
        width: boxRight - boxLeft
        anchors.verticalCenter: parent.verticalCenter
        horizontalAlignment: Text.AlignHCenter
        fontSizeMode: Text.HorizontalFit
        minimumPixelSize: 7
        text: g.kind
        color: "#e6edf3"
        font.pixelSize: single ? 9 : 10
        font.bold: true
    }

    // INPUT symbol (click to toggle) and OUTPUT symbol (lamp, driven by the simulator)
    Rectangle
    {
        anchors.fill: parent
        visible: g.isTerminal
        radius: 4
        color: g.lit ? (g.kind === "INPUT" ? "#2ea043" : "#d29922") : "#3b4252"
        border.color: "#e6edf3"
        border.width: 2

        Text
        {
            anchors.centerIn: parent
            color: "white"
            font.pixelSize: 13
            font.bold: true
            text: g.caption
        }
    }

    // selection ring: dashed outline that marches around the selected gate
    Shape
    {
        id: ring
        readonly property real pad: 7
        readonly property real r: 8
        visible: !g.preview && sandbox.selected !== null && sandbox.selected.ref === g
        x: -pad
        y: -pad
        z: -1
        width: g.width + 2 * pad
        height: g.height + 2 * pad
        preferredRendererType: Shape.CurveRenderer

        ShapePath
        {
            id: ringPath
            strokeColor: sandbox.selectColor
            strokeWidth: 2
            fillColor: "transparent"
            strokeStyle: ShapePath.DashLine
            dashPattern: [3, 2]
            startX: ring.r; startY: 0
            PathLine { x: ring.width - ring.r; y: 0 }
            PathArc { x: ring.width; y: ring.r; radiusX: ring.r; radiusY: ring.r }
            PathLine { x: ring.width; y: ring.height - ring.r }
            PathArc { x: ring.width - ring.r; y: ring.height; radiusX: ring.r; radiusY: ring.r }
            PathLine { x: ring.r; y: ring.height }
            PathArc { x: 0; y: ring.height - ring.r; radiusX: ring.r; radiusY: ring.r }
            PathLine { x: 0; y: ring.r }
            PathArc { x: ring.r; y: 0; radiusX: ring.r; radiusY: ring.r }
        }

        // dashOffset is in stroke widths: one full dash + gap = 5
        NumberAnimation
        {
            target: ringPath
            property: "dashOffset"
            from: 5
            to: 0
            duration: 450
            loops: Animation.Infinite
            running: ring.visible
        }
    }

    // left: select (and drag to move), double-click toggles an INPUT; right: delete
    MouseArea
    {
        property real sx: 0
        property real sy: 0

        anchors.fill: parent
        enabled: !g.preview
        acceptedButtons: Qt.LeftButton | Qt.RightButton
        hoverEnabled: true          // hover info window for complex parts (sandbox.hoverPart)
        drag.target: (pressedButtons & Qt.RightButton) ? null : g

        onEntered: sandbox.hoverPart(g, mouseX, mouseY)
        onExited: sandbox.hoverEnd(g)
        onPositionChanged: (mouse) =>
        {
            if (!pressed)
                sandbox.hoverPart(g, mouse.x, mouse.y)
        }
        drag.minimumX: 0
        drag.maximumX: sandbox.board.width - g.width
        drag.minimumY: 0
        drag.maximumY: sandbox.board.height - g.height

        onPressed: (mouse) =>
        {
            sandbox.hideHover()
            if (mouse.button === Qt.RightButton)
            {
                sandbox.deleteGate(g)
                return
            }
            sx = g.x
            sy = g.y
            sandbox.select("gate", g)
        }
        onReleased: (mouse) =>
        {
            if (mouse.button !== Qt.LeftButton)
                return
            sandbox.snapToGrid(g)
            if (g.x !== sx || g.y !== sy)
            {
                var ox = sx, oy = sy
                sandbox.pushUndo(function() { g.x = ox; g.y = oy }, false)
            }
        }
        onDoubleClicked: (mouse) =>
        {
            if (mouse.button === Qt.LeftButton && g.kind === "INPUT")
                sandbox.toggleInput(g)
        }
    }

    // pins: indices 0..inCount-1 are inputs, then the outputs (spec order = the core's pin order).
    // Resizable parts get a fixed pool of maxPins pins and only the first inCount + outCount are
    // active: changing a part's settings never destroys pins that wires / undo still point at.
    // Every other part gets exactly its own pins.
    Repeater
    {
        id: pins
        model: (g.preview || !g.resizable) ? g.inCount + g.outCount : sandbox.maxPins

        delegate: Rectangle
        {
            readonly property var gate: g
            readonly property int pinIndex: index
            readonly property bool active: index < g.inCount + g.outCount
            readonly property bool isOutput: index >= g.inCount
            /// Width in bits (1 except bus pins of INPUT / OUTPUT / SPLITTER / MERGER / custom ports).
            readonly property int bits: !active ? 1 : ((isOutput ? g.spec.outWidths[index - g.inCount] : g.spec.inWidths[index]) || 1)
            // (|| "": bindings can briefly see the new spec before `active` updates)
            readonly property string pinLabel: (!active ? "" : (isOutput ? g.spec.outs[index - g.inCount] : g.spec.ins[index])) || ""
            property bool connected: false                   // set by sandbox.refreshPins()
            readonly property real cx: g.x + x + width / 2    // centre, in canvas coordinates
            readonly property real cy: g.y + y + height / 2

            width: 12
            height: 12
            radius: 6
            // 1-bit: white when connected, dull when not; bus: its width colour (dull when not
            // connected) inside a white ring
            color: g.preview ? "#8b949e"
                 : bits > 1 ? (connected ? sandbox.busColor(bits) : sandbox.dull(sandbox.busColor(bits)))
                 : (connected ? sandbox.wireConnected : sandbox.wireDisconnected)
            border.color: bits > 1 && !g.preview ? "white" : "#1e2127"
            border.width: bits > 1 && !g.preview ? 2 : 1
            visible: active
            x: isOutput ? g.width - 6 : -6
            readonly property int sideIndex: isOutput ? index - g.inCount : index
            readonly property int sideCount: isOutput ? g.outCount : g.inCount
            y: (active ? g.pinY(sideIndex, sideCount) : 0) - 6

            // snap hint: ring around the pin a dragged wire end / junction will connect to
            Rectangle
            {
                anchors.centerIn: parent
                width: 22
                height: 22
                radius: 11
                color: "transparent"
                border.width: 2
                visible: sandbox.snapPin === parent
                // amber: this pin has a different width than the wire / junction being dropped
                border.color: sandbox.snapOk ? sandbox.selectColor : "#d29922"
            }

            // left: draw / pick up a wire (Shift: always a new one); right: delete its wires
            MouseArea
            {
                anchors.fill: parent
                anchors.margins: -5
                enabled: !g.preview && parent.active
                acceptedButtons: Qt.LeftButton | Qt.RightButton

                onPressed: (mouse) =>
                {
                    if (mouse.button === Qt.RightButton)
                    {
                        sandbox.deletePinWires(parent)
                        return
                    }
                    var p = mapToItem(sandbox.board, mouse.x, mouse.y)
                    sandbox.pressPin(parent, p.x, p.y, (mouse.modifiers & Qt.ShiftModifier) !== 0)
                }
                onPositionChanged: (mouse) =>
                {
                    var p = mapToItem(sandbox.board, mouse.x, mouse.y)
                    sandbox.dragWire(p.x, p.y)
                }
                onReleased: (mouse) =>
                {
                    if (mouse.button !== Qt.LeftButton)
                        return
                    var p = mapToItem(sandbox.board, mouse.x, mouse.y)
                    sandbox.finishWire(p.x, p.y)
                }
            }
        }
    }
}
