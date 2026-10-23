import QtQuick
import QtQuick.Controls
import QtQuick.Layouts

ApplicationWindow
{
    id: window
    width: 1000
    height: 650
    visible: true
    title: "Sandbox"

    signal user_submit(var nets, var gates, var inputs)
    signal layout_changed()   // emitted when wiring, gate set, or an input value changes

    // ------------------------------------------------------------------
    // State
    // ------------------------------------------------------------------
    property var gates: []          // every placed item (gates and INPUTs), creation order
    property var wires: []          // { a, ax, ay, b, bx, by }  a / b = pin item or null (free end)
    property var activeWire: null   // wire whose end is being dragged right now
    property string activeEnd: "b"  // which end of activeWire: "a" or "b"
    property var activeBefore: null // state of the wire before it was grabbed (null = brand new wire)
    property real pressX: 0
    property real pressY: 0
    property int nextGateId: 0
    property int nextInputIndex: 0
    property var undoStack: []      // { type, ... } entries, newest last
    property int undoDepth: 0       // = undoStack.length, lets the undo button react

    readonly property color wireDisconnected: "red"   // red: not connected
    readonly property color wireConnected: "white"      // white: connected
    readonly property color wireOff: "gray"      // white: connected
    readonly property color wireOn: "white"      // white: connected

    // ------------------------------------------------------------------
    // Wire handling (called by the canvas background and by every pin)
    // ------------------------------------------------------------------
    function snap(w)
    {
        return { a: w.a, ax: w.ax, ay: w.ay, b: w.b, bx: w.bx, by: w.by }
    }

    function restore(w, s)
    {
        w.a = s.a; w.ax = s.ax; w.ay = s.ay
        w.b = s.b; w.bx = s.bx; w.by = s.by
    }

    // start a brand new wire (pin may be null = starts on empty canvas)
    function beginWire(pin, x, y)
    {
        var w = { a: pin, ax: x, ay: y, b: null, bx: x, by: y }
        wires.push(w)
        activeWire = w
        activeEnd = "b"
        activeBefore = null
        pressX = x
        pressY = y
        wireLayer.requestPaint()
    }

    // pick up one end of an existing wire; the end follows the mouse until released
    function grabEnd(w, end, x, y)
    {
        activeWire = w
        activeEnd = end
        activeBefore = snap(w)
        pressX = x
        pressY = y
        w[end] = null
        w[end + "x"] = x
        w[end + "y"] = y
        refreshPins()
        wireLayer.requestPaint()
    }

    // press on empty canvas: grab a wire's free end if one is there, otherwise draw a new wire
    function pressCanvas(x, y)
    {
        var ends = ["a", "b"]
        for (var i = wires.length - 1; i >= 0; --i)
        {
            for (var k = 0; k < 2; ++k)
            {
                var w = wires[i]
                var e = ends[k]
                if (!w[e])
                {
                    var dx = w[e + "x"] - x
                    var dy = w[e + "y"] - y
                    if (dx * dx + dy * dy <= 100)
                    {
                        grabEnd(w, e, x, y)
                        return
                    }
                }
            }
        }
        beginWire(null, x, y)
    }

    // press on a pin: grab the newest wire end attached to it, otherwise draw a new wire.
    // Holding Shift always draws a new wire (for several wires from one pin).
    function pressPin(pin, x, y, forceNew)
    {
        if (!forceNew)
        {
            for (var i = wires.length - 1; i >= 0; --i)
            {
                if (wires[i].a === pin) { grabEnd(wires[i], "a", x, y); return }
                if (wires[i].b === pin) { grabEnd(wires[i], "b", x, y); return }
            }
        }
        beginWire(pin, x, y)
    }

    function dragWire(x, y)
    {
        if (!activeWire)
            return
        activeWire[activeEnd + "x"] = x
        activeWire[activeEnd + "y"] = y
        wireLayer.requestPaint()
    }

    function finishWire(x, y)
    {
        var w = activeWire
        if (!w)
            return
        activeWire = null

        var other = (activeEnd === "a") ? "b" : "a"
        var pin = pinAt(x, y)
        var moved = Math.sqrt((x - pressX) * (x - pressX) + (y - pressY) * (y - pressY)) >= 4

        if (!moved || (pin && pin === w[other]))
        {
            // plain click, or dropped on the wire's own other pin: cancel
            if (activeBefore)
                restore(w, activeBefore)
            else
                wires.splice(wires.indexOf(w), 1)
        }
        else
        {
            if (pin)
                w[activeEnd] = pin
            else
            {
                w[activeEnd] = null
                w[activeEnd + "x"] = x
                w[activeEnd + "y"] = y
            }
            pushUndo(activeBefore ? { type: "wireEdit", wire: w, before: activeBefore }
                                  : { type: "wire", wire: w })
            if ((w.a && w.b) || (activeBefore && activeBefore.a && activeBefore.b))
                layout_changed()
        }

        activeBefore = null
        refreshPins()
        wireLayer.requestPaint()
    }

    // a pin is "connected" when a wire has pins on both of its ends
    function refreshPins()
    {
        var i, j, rep
        for (i = 0; i < gates.length; ++i)
        {
            rep = gates[i].pinRepeater
            for (j = 0; j < rep.count; ++j)
                rep.itemAt(j).connected = false
        }
        for (i = 0; i < wires.length; ++i)
        {
            if (wires[i].a && wires[i].b)
            {
                wires[i].a.connected = true
                wires[i].b.connected = true
            }
        }
    }

    function pinAt(x, y)
    {
        var best = null
        var bestDist = 14
        for (var i = 0; i < gates.length; ++i)
        {
            var rep = gates[i].pinRepeater
            for (var j = 0; j < rep.count; ++j)
            {
                var p = rep.itemAt(j)
                var dx = p.cx - x
                var dy = p.cy - y
                var d = Math.sqrt(dx * dx + dy * dy)
                if (d < bestDist)
                {
                    best = p
                    bestDist = d
                }
            }
        }
        return best
    }

    // called when a tile dragged from the palette is released
    function dropGate(g)
    {
        var p = g.parent.mapToItem(world, g.x, g.y)
        var cx = p.x + g.width / 2
        var cy = p.y + g.height / 2
        if (cx < 0 || cy < 0 || cx > world.width || cy > world.height)
        {
            g.destroy()          // released outside the canvas: cancel
            return
        }

        g.parent = world
        g.x = Math.max(0, Math.min(world.width - g.width, p.x))
        g.y = Math.max(0, Math.min(world.height - g.height, p.y))
        g.z = 2
        g.gateId = nextGateId++
        if (g.kind === "INPUT")
        {
            var n = nextInputIndex++
            g.label = n < 26 ? String.fromCharCode(65 + n) : "I" + n
        }
        gates.push(g)
        pushUndo({ type: "place", gate: g })
        layout_changed()
    }

    function removeGate(g)
    {
        // free any wire end still attached to it (normally none, undo runs newest-first)
        var ends = ["a", "b"]
        for (var i = 0; i < wires.length; ++i)
        {
            for (var k = 0; k < 2; ++k)
            {
                var e = ends[k]
                if (wires[i][e] && wires[i][e].gate === g)
                {
                    wires[i][e + "x"] = wires[i][e].cx
                    wires[i][e + "y"] = wires[i][e].cy
                    wires[i][e] = null
                }
            }
        }
        gates.splice(gates.indexOf(g), 1)
        g.destroy()
    }

    // ------------------------------------------------------------------
    // Undo / clear
    // ------------------------------------------------------------------
    function pushUndo(action)
    {
        undoStack.push(action)
        undoDepth = undoStack.length
    }

    function undo()
    {
        if (activeWire || undoStack.length === 0)
            return
        var a = undoStack.pop()
        undoDepth = undoStack.length

        if (a.type === "place")
        {
            if (a.gate.kind === "INPUT")
                nextInputIndex--         // so the label is reused: A, B, (undo B), B
            removeGate(a.gate)
        }
        else if (a.type === "move")
        {
            a.gate.x = a.x
            a.gate.y = a.y
        }
        else if (a.type === "toggle")
            a.gate.value = !a.gate.value
        else if (a.type === "wire")
            wires.splice(wires.indexOf(a.wire), 1)
        else if (a.type === "wireEdit")
            restore(a.wire, a.before)

        refreshPins()
        wireLayer.requestPaint()
        layout_changed()
    }

    // back to the state the window had at launch
    function clearAll()
    {
        activeWire = null
        activeBefore = null
        for (var i = 0; i < gates.length; ++i)
            gates[i].destroy()
        gates = []
        wires = []
        undoStack = []
        undoDepth = 0
        nextGateId = 0
        nextInputIndex = 0
        wireLayer.requestPaint()
        layout_changed()
    }

    // ------------------------------------------------------------------
    // Netlist extraction. SimWrapper calls these three (see notes):
    //   getNets()   -> ["a", "b", "n0", ...]
    //   getInputs() -> [{ name: "A", net: "a", value: true }, ...]
    //   getGates()  -> [{ type: "NAND", inputs: ["a","b"], outputs: ["n0"] }, ...]
    // ------------------------------------------------------------------
    function pinKey(pin)
    {
        return pin.gate.gateId + (pin.isOutput ? "o" : "i" + pin.pinIndex)
    }

    function buildNets()
    {
        var uf = {}
        function find(k)
        {
            while (uf[k] !== k)
            {
                uf[k] = uf[uf[k]]
                k = uf[k]
            }
            return k
        }

        var i, j, rep, r
        for (i = 0; i < gates.length; ++i)
        {
            rep = gates[i].pinRepeater
            for (j = 0; j < rep.count; ++j)
            {
                var k = pinKey(rep.itemAt(j))
                uf[k] = k
            }
        }

        // pins joined by a wire share a net
        for (i = 0; i < wires.length; ++i)
        {
            var w = wires[i]
            if (w.a && w.b)
                uf[find(pinKey(w.a))] = find(pinKey(w.b))
        }

        var names = {}
        var order = []
        var n = 0

        // a net driven by an INPUT is named after it ("A" -> "a")
        for (i = 0; i < gates.length; ++i)
        {
            if (gates[i].kind !== "INPUT")
                continue
            r = find(pinKey(gates[i].pinRepeater.itemAt(0)))
            if (!(r in names))
            {
                names[r] = gates[i].label.toLowerCase()
                order.push(names[r])
            }
        }

        // every remaining net (including unconnected pins) gets "n0", "n1", ...
        for (i = 0; i < gates.length; ++i)
        {
            rep = gates[i].pinRepeater
            for (j = 0; j < rep.count; ++j)
            {
                r = find(pinKey(rep.itemAt(j)))
                if (!(r in names))
                {
                    names[r] = "n" + n++
                    order.push(names[r])
                }
            }
        }

        return {
            all: order,
            of: function(pin) { return names[find(pinKey(pin))] }
        }
    }

    function getNets()
    {
        return buildNets().all
    }

    function getInputs()
    {
        var nets = buildNets()
        var out = []
        for (var i = 0; i < gates.length; ++i)
        {
            var g = gates[i]
            if (g.kind === "INPUT")
                out.push({ name: g.label, net: nets.of(g.pinRepeater.itemAt(0)), value: g.value })
        }
        return out
    }

    function getGates()
    {
        var nets = buildNets()
        var out = []
        for (var i = 0; i < gates.length; ++i)
        {
            var g = gates[i]
            if (g.kind === "INPUT")
                continue
            var ins = []
            for (var j = 0; j < g.inCount; ++j)
                ins.push(nets.of(g.pinRepeater.itemAt(j)))
            out.push({ type: g.kind, inputs: ins, outputs: [nets.of(g.pinRepeater.itemAt(g.inCount))] })
        }
        return out
    }

    Shortcut
    {
        sequences: [StandardKey.Undo]
        onActivated: window.undo()
    }

    // ------------------------------------------------------------------
    // One component for every placeable item: AND OR NOT XOR NAND INPUT
    // ------------------------------------------------------------------
    Component
    {
        id: gateComp

        Item
        {
            id: g
            property string kind: "AND"
            property bool preview: false     // true for the icons in the palette
            property bool value: false       // INPUT only
            property string label: ""        // INPUT only
            property int gateId: -1
            readonly property int inCount: kind === "INPUT" ? 0 : (kind === "NOT" ? 1 : 2)
            property alias pinRepeater: pins

            width: kind === "INPUT" ? 60 : 80
            height: kind === "INPUT" ? 36 : 50

            onKindChanged: art.requestPaint()
            onXChanged: wireLayer.requestPaint()
            onYChanged: wireLayer.requestPaint()

            // gate symbol
            Canvas
            {
                id: art
                anchors.fill: parent
                visible: g.kind !== "INPUT"

                onPaint:
                {
                    var ctx = getContext("2d")
                    ctx.clearRect(0, 0, width, height)

                    var w = width, h = height, mid = h / 2
                    var bubble = (g.kind === "NAND" || g.kind === "NOT")
                    var x0 = 6 + (g.kind === "XOR" ? 6 : 0)
                    var x1 = w - 6 - (bubble ? 8 : 0)
                    var d = x1 - x0
                    var ins = (g.kind === "NOT") ? [mid] : [h * 0.3, h * 0.7]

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
                    if (g.kind === "AND" || g.kind === "NAND")
                    {
                        var xm = x0 + d * 0.5
                        var cx = xm + (x1 - xm) * 4 / 3
                        ctx.moveTo(x0, 1)
                        ctx.lineTo(xm, 1)
                        ctx.bezierCurveTo(cx, 1, cx, h - 1, xm, h - 1)
                        ctx.lineTo(x0, h - 1)
                        ctx.closePath()
                    }
                    else if (g.kind === "NOT")
                    {
                        ctx.moveTo(x0, 2)
                        ctx.lineTo(x1, mid)
                        ctx.lineTo(x0, h - 2)
                        ctx.closePath()
                    }
                    else // OR, XOR
                    {
                        ctx.moveTo(x0, 1)
                        ctx.bezierCurveTo(x0 + d * 0.5, 1, x0 + d * 0.8, h * 0.25, x1, mid)
                        ctx.bezierCurveTo(x0 + d * 0.8, h * 0.75, x0 + d * 0.5, h - 1, x0, h - 1)
                        ctx.quadraticCurveTo(x0 + d * 0.25, mid, x0, 1)
                        ctx.closePath()
                    }
                    ctx.fill()
                    ctx.stroke()

                    // XOR: extra curve behind the body
                    if (g.kind === "XOR")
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

            // INPUT symbol: click to toggle
            Rectangle
            {
                anchors.fill: parent
                visible: g.kind === "INPUT"
                radius: 4
                color: (!g.preview && g.value) ? "#2ea043" : "#3b4252"
                border.color: "#e6edf3"
                border.width: 2

                Text
                {
                    anchors.centerIn: parent
                    color: "white"
                    font.pixelSize: 13
                    font.bold: true
                    text: g.preview ? "IN" : g.label + " = " + (g.value ? "1" : "0")
                }
            }

            // move the item; a press-release without movement toggles an INPUT
            MouseArea
            {
                property real sx: 0
                property real sy: 0

                anchors.fill: parent
                enabled: !g.preview
                drag.target: g
                drag.minimumX: 0
                drag.maximumX: world.width - g.width
                drag.minimumY: 0
                drag.maximumY: world.height - g.height

                onPressed:
                {
                    sx = g.x
                    sy = g.y
                }
                onReleased:
                {
                    if (Math.abs(g.x - sx) >= 3 || Math.abs(g.y - sy) >= 3)
                        window.pushUndo({ type: "move", gate: g, x: sx, y: sy })
                    else if (g.kind === "INPUT")
                    {
                        g.value = !g.value
                        window.pushUndo({ type: "toggle", gate: g })
                        window.layout_changed()
                    }
                }
            }

            // pins: indices 0..inCount-1 are inputs, index inCount is the output
            Repeater
            {
                id: pins
                model: g.inCount + 1

                delegate: Rectangle
                {
                    readonly property var gate: g
                    readonly property int pinIndex: index
                    readonly property bool isOutput: index === g.inCount
                    property bool connected: false                   // set by window.refreshPins()
                    readonly property real cx: g.x + x + width / 2    // centre, in canvas coordinates
                    readonly property real cy: g.y + y + height / 2

                    width: 12
                    height: 12
                    radius: 6
                    color: g.preview ? "#8b949e" : (connected ? window.wireConnected : window.wireDisconnected)
                    border.color: "#1e2127"
                    border.width: 1
                    x: isOutput ? g.width - 6 : -6
                    y: ((isOutput || g.inCount === 1) ? g.height / 2 : (index === 0 ? g.height * 0.3 : g.height * 0.7)) - 6

                    MouseArea
                    {
                        anchors.fill: parent
                        anchors.margins: -5
                        enabled: !g.preview

                        onPressed: (mouse) =>
                        {
                            var p = mapToItem(world, mouse.x, mouse.y)
                            window.pressPin(parent, p.x, p.y, (mouse.modifiers & Qt.ShiftModifier) !== 0)
                        }
                        onPositionChanged: (mouse) =>
                        {
                            var p = mapToItem(world, mouse.x, mouse.y)
                            window.dragWire(p.x, p.y)
                        }
                        onReleased: (mouse) =>
                        {
                            var p = mapToItem(world, mouse.x, mouse.y)
                            window.finishWire(p.x, p.y)
                        }
                    }
                }
            }
        }
    }

    //layout for draggable gates
    RowLayout
    {
        anchors.fill: parent
        spacing: 0

        //drag source for gate types
        Rectangle
        {
            Layout.preferredWidth: 160
            Layout.fillHeight: true
            color: "#2b2f38"
            z: 10 //draw above the canvas so dragged tiles aren't hidden

            //submit button, user presses it and the SandboxWindow class checks for errors then runs a sim
            Rectangle
            {
                id: customButton
                width: 100; height: 50
                x: 10
                y: 500
                color: "darkgray"
                Text { text: "submit" }

                MouseArea
                {
                    anchors.fill: parent
                    onClicked: window.user_submit(getNets(), getGates(), getInputs())
                }
            }
            //clear button: removes everything and resets the sandbox to its launch state
            Rectangle
            {
                id: clearButton
                width: 100; height: 50
                x: 10
                y: 560
                color: "darkgray"
                Text { text: "clear" }

                MouseArea
                {
                    anchors.fill: parent
                    onClicked: window.clearAll()
                }
            }
            ColumnLayout
            {
                anchors.fill: parent
                anchors.margins: 12
                spacing: 12

                Text
                {
                    text: "Gates"
                    color: "white"
                    font.pixelSize: 16
                    font.bold: true
                }

                Repeater
                {
                    model: ["AND", "OR", "NOT", "XOR", "NAND", "INPUT"]

                    delegate: Rectangle
                    {
                        id: tile
                        Layout.fillWidth: true
                        Layout.preferredHeight: 62
                        radius: 4
                        color: "#3a404c"

                        Text
                        {
                            x: 8
                            anchors.verticalCenter: parent.verticalCenter
                            text: modelData
                            color: "#c9d1d9"
                            font.pixelSize: 11
                        }

                        // fixed-size slot that holds the preview icon
                        Item
                        {
                            id: slot
                            width: 80
                            height: 50
                            anchors.right: parent.right
                            anchors.rightMargin: 10
                            anchors.verticalCenter: parent.verticalCenter
                        }

                        Component.onCompleted:
                        {
                            var icon = gateComp.createObject(slot, { kind: modelData, preview: true })
                            icon.x = slot.width - icon.width
                            icon.y = (slot.height - icon.height) / 2
                        }

                        // dragging a tile spawns a real item that follows the mouse
                        MouseArea
                        {
                            property var ghost: null

                            anchors.fill: parent

                            onPressed: (mouse) =>
                            {
                                var p = mapToItem(window.contentItem, mouse.x, mouse.y)
                                ghost = gateComp.createObject(window.contentItem, { kind: modelData, z: 100 })
                                ghost.x = p.x - ghost.width / 2
                                ghost.y = p.y - ghost.height / 2
                            }
                            onPositionChanged: (mouse) =>
                            {
                                if (!ghost)
                                    return
                                var p = mapToItem(window.contentItem, mouse.x, mouse.y)
                                ghost.x = p.x - ghost.width / 2
                                ghost.y = p.y - ghost.height / 2
                            }
                            onReleased:
                            {
                                if (!ghost)
                                    return
                                window.dropGate(ghost)
                                ghost = null
                            }
                        }
                    }
                }

                Item { Layout.fillHeight: true } // spacer
            }
        }

        // --- Canvas: where gates get placed, wired, and (eventually) simulated ---
        Rectangle
        {
            id: world
            Layout.fillWidth: true
            Layout.fillHeight: true
            color: "#1e2127"
            clip: true

            // empty area: press + drag draws a wire
            MouseArea
            {
                anchors.fill: parent
                onPressed: (mouse) => window.pressCanvas(mouse.x, mouse.y)
                onPositionChanged: (mouse) => window.dragWire(mouse.x, mouse.y)
                onReleased: (mouse) => window.finishWire(mouse.x, mouse.y)
            }

            // all wires are painted here (above the background, below the gates)
            Canvas
            {
                id: wireLayer
                anchors.fill: parent
                z: 1

                onPaint:
                {
                    var ctx = getContext("2d")
                    ctx.clearRect(0, 0, width, height)
                    ctx.lineWidth = 4
                    ctx.lineCap = "round"
                    for (var i = 0; i < window.wires.length; ++i)
                    {
                        var w = window.wires[i]
                        var ax = w.a ? w.a.cx : w.ax, ay = w.a ? w.a.cy : w.ay
                        var bx = w.b ? w.b.cx : w.bx, by = w.b ? w.b.cy : w.by
                        var col = (w.a && w.b) ? window.wireConnected : window.wireDisconnected
                        ctx.strokeStyle = col
                        ctx.fillStyle = col

                        ctx.beginPath()
                        ctx.moveTo(ax, ay)
                        ctx.lineTo(bx, by)
                        ctx.stroke()

                        // free ends get a handle: that is where the wire can be picked up again
                        if (!w.a) { ctx.beginPath(); ctx.arc(ax, ay, 6, 0, 2 * Math.PI); ctx.fill() }
                        if (!w.b) { ctx.beginPath(); ctx.arc(bx, by, 6, 0, 2 * Math.PI); ctx.fill() }
                    }
                }
            }

            // undo button
            Rectangle
            {
                anchors.top: parent.top
                anchors.right: parent.right
                anchors.margins: 10
                width: 70
                height: 30
                z: 5
                radius: 4
                color: "#3a404c"
                opacity: window.undoDepth > 0 ? 1.0 : 0.4

                Text { anchors.centerIn: parent; text: "undo"; color: "white" }

                MouseArea
                {
                    anchors.fill: parent
                    onClicked: window.undo()
                }
            }
        }
    }
    minimumWidth: window.Layout.minimumWidth
      minimumHeight: window.Layout.minimumHeight
}
