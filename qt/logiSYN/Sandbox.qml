import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import QtQuick.Shapes

ApplicationWindow
{
    id: window
    width: 1000
    height: 720
    visible: true
    title: "Sandbox"

    signal user_submit(var nets, var gates, var inputs, var outputs, string mode)
    signal custom_circuit()   // placeholder button in the toolbar
    signal layout_changed()   // emitted when wiring or the gate set changes (results go stale)
    signal input_toggled(string name, bool value)   // an INPUT switch was flipped
    signal step_requested()   // "next" button in step mode

    // ------------------------------------------------------------------
    // State
    // ------------------------------------------------------------------
    property var gates: []          // every placed item (gates and INPUTs), creation order
    property var wires: []          // { a, ax, ay, b, bx, by }  a / b = pin item, junction, or null (free end)
    property var junctions: []      // { isJunction: true, id, x, y }  branch points placed on wires
    property var graveyard: []      // gates deleted with right-click: hidden, kept alive so undo can bring them back
    property var activeWire: null   // wire whose end is being dragged right now
    property string activeEnd: "b"  // which end of activeWire: "a" or "b"
    property var activeBefore: null // state of the wire before it was grabbed (null = brand new wire)
    property var activeSplit: null  // split made when the drag started on a wire body (see splitWire)
    property var pressHit: null     // { wire, x, y }: canvas press landed on a wire body, nothing started yet
    property var dragJunction: null // junction being moved
    property real dragJunctionX: 0  // its position when the drag started
    property real dragJunctionY: 0
    property var snapPin: null      // pin a dragged wire end / junction would connect to (highlighted)
    property real pressX: 0
    property real pressY: 0
    property int nextGateId: 0
    property int nextJunctionId: 0
    property int nextInputIndex: 0
    property int nextOutputIndex: 0
    property string evalMode: "instant"   // "instant" or "step"; sent along with user_submit
    property var undoStack: []      // { revert: function, layout: bool } entries, newest last
    property int undoDepth: 0       // = undoStack.length, lets the undo button react
    property var selected: null     // { kind: "gate" | "wire" | "junction", ref } or null
    property var netCache: null     // buildNets() result for painting; reset by commit()

    // view: the board is boardWidth x boardHeight world units, shown at `zoom` and scrolled by the Flickable
    property real zoom: 1.0
    readonly property real minZoom: 0.25
    readonly property real maxZoom: 3.0
    readonly property var zoomPresets: [0.25, 0.33, 0.5, 0.67, 0.75, 0.9, 1.0, 1.25, 1.5, 1.75, 2.0, 2.5, 3.0]
    readonly property int boardWidth: 3000
    readonly property int boardHeight: 2000
    property bool panning: false    // middle-drag in progress
    property real panLastX: 0
    property real panLastY: 0

    readonly property int gridSize: 10    // gates snap to this grid when dropped / moved
    readonly property int pinStub: 14     // wires leave / enter a pin horizontally for this long
    readonly property int detourMargin: 12 // feedback wires pass this far outside the gates

    readonly property color wireDisconnected: "red"   // red: not connected
    readonly property color wireConnected: "white"      // white: connected
    readonly property color wireOff: "gray"      // simulated net is 0
    readonly property color wireOn: "#2ea043"    // simulated net is 1
    readonly property color wireUnknown: "#d29922" // simulated net is X or Z
    readonly property color wireUnevaluated: "#a371f7" // preview: value not guaranteed (flip-flop / latch / loop / floating)
    readonly property color selectColor: "#58a6ff" // selection ring / net glow

    // last results from the simulator (set by applySimState, cleared on layout_changed)
    property var netValues: ({})    // { "a": "1", "n0": "0", ... }
    property string simTime: ""
    property string simStatus: ""

    // ------------------------------------------------------------------
    // Wire ends: a pin item, a junction object, or null (free end at ax/ay or bx/by)
    // ------------------------------------------------------------------
    function isJunction(o)
    {
        return !!o && o.isJunction === true
    }

    function isPin(o)
    {
        return !!o && o.isJunction !== true
    }

    function endPos(w, e)
    {
        var o = w[e]
        if (!o)
            return { x: w[e + "x"], y: w[e + "y"] }
        if (o.isJunction === true)
            return { x: o.x, y: o.y }
        return { x: o.cx, y: o.cy }
    }

    // direction a wire leaves this end: +1 right (output pin), -1 left (input pin), 0 any (junction / free)
    function endDir(o)
    {
        if (!isPin(o))
            return 0
        return o.isOutput ? 1 : -1
    }

    // ------------------------------------------------------------------
    // Orthogonal routing. routeOf(w) is the single source of a wire's shape:
    // painting, hit-testing and junction placement all use it.
    // ------------------------------------------------------------------
    function routeOf(w)
    {
        var A = endPos(w, "a"), B = endPos(w, "b")
        var da = endDir(w.a), db = endDir(w.b)
        var ga = isPin(w.a) ? w.a.gate : null
        var gb = isPin(w.b) ? w.b.gate : null
        // route from the "source-like" end: output pins first, directed ends before free ones
        if ((da === 0 && db !== 0) || (da === -1 && db === 1))
            return simplify(routePts(B, db, gb, A, da, ga).reverse())
        return simplify(routePts(A, da, ga, B, db, gb))
    }

    function routePts(A, da, ga, B, db, gb)
    {
        var S = pinStub, M = detourMargin
        var A1 = da ? { x: A.x + da * S, y: A.y } : A
        var B1 = db ? { x: B.x + db * S, y: B.y } : B
        var pts = [A]
        if (da)
            pts.push(A1)

        if (da && db)
        {
            if (da === 1 && db === -1)
            {
                if (B1.x >= A1.x)
                {
                    // forward: horizontal - vertical - horizontal
                    var mx = (A1.x + B1.x) / 2
                    pts.push({ x: mx, y: A1.y }, { x: mx, y: B1.y })
                }
                else
                {
                    // feedback (target is behind the source): loop above or below both gates
                    var top = Math.min(ga.y, gb.y)
                    var bot = Math.max(ga.y + ga.height, gb.y + gb.height)
                    var dy = (A.y + B.y) / 2 >= (top + bot) / 2 ? bot + M : top - M
                    pts.push({ x: A1.x, y: dy }, { x: B1.x, y: dy })
                }
            }
            else
            {
                // output -> output or input -> input: meet beyond the outermost stub
                var X = da === 1 ? Math.max(A1.x, B1.x) : Math.min(A1.x, B1.x)
                pts.push({ x: X, y: A1.y }, { x: X, y: B1.y })
            }
        }
        else if (da)
        {
            if ((B.x - A1.x) * da >= 0)
                pts.push({ x: B.x, y: A1.y })                   // L: across, then up / down
            else if (B.y > ga.y - M && B.y < ga.y + ga.height + M)
            {
                // the other end sits behind this gate: go around it
                var dy2 = B.y < ga.y + ga.height / 2 ? ga.y - M : ga.y + ga.height + M
                pts.push({ x: A1.x, y: dy2 }, { x: B.x, y: dy2 })
            }
            else
                pts.push({ x: A1.x, y: B.y })                   // L: up / down, then back
        }
        else
            pts.push({ x: B.x, y: A.y })

        if (db)
            pts.push(B1)
        pts.push(B)
        return pts
    }

    // drop repeated points and corners that are not corners (three points on one line)
    function simplify(pts)
    {
        var out = []
        for (var i = 0; i < pts.length; ++i)
        {
            var p = pts[i]
            if (out.length > 0)
            {
                var q = out[out.length - 1]
                if (Math.abs(p.x - q.x) < 0.5 && Math.abs(p.y - q.y) < 0.5)
                    continue
            }
            if (out.length > 1)
            {
                var r = out[out.length - 2], s = out[out.length - 1]
                if ((Math.abs(r.x - s.x) < 0.5 && Math.abs(s.x - p.x) < 0.5)
                        || (Math.abs(r.y - s.y) < 0.5 && Math.abs(s.y - p.y) < 0.5))
                    out.pop()
            }
            out.push(p)
        }
        return out
    }

    function strokeRoute(ctx, pts)
    {
        ctx.beginPath()
        ctx.moveTo(pts[0].x, pts[0].y)
        for (var i = 1; i < pts.length; ++i)
            ctx.lineTo(pts[i].x, pts[i].y)
        ctx.stroke()
    }

    // closest point on segment p-q to (x, y)
    function segClosest(p, q, x, y)
    {
        var dx = q.x - p.x, dy = q.y - p.y
        var len = dx * dx + dy * dy
        var t = len > 0 ? ((x - p.x) * dx + (y - p.y) * dy) / len : 0
        t = Math.max(0, Math.min(1, t))
        var cx = p.x + t * dx, cy = p.y + t * dy
        return { x: cx, y: cy, d: Math.sqrt((cx - x) * (cx - x) + (cy - y) * (cy - y)) }
    }

    // wire whose drawn route passes within 6px of (x, y): { wire, x, y } (x / y = closest point), or null
    function wireAt(x, y)
    {
        var best = null
        var bestDist = tol(6)
        for (var i = wires.length - 1; i >= 0; --i)
        {
            var pts = routeOf(wires[i])
            for (var k = 1; k < pts.length; ++k)
            {
                var c = segClosest(pts[k - 1], pts[k], x, y)
                if (c.d < bestDist)
                {
                    best = { wire: wires[i], x: c.x, y: c.y }
                    bestDist = c.d
                }
            }
        }
        return best
    }

    function junctionAt(x, y, radius)
    {
        for (var i = junctions.length - 1; i >= 0; --i)
        {
            var dx = junctions[i].x - x, dy = junctions[i].y - y
            if (dx * dx + dy * dy <= radius * radius)
                return junctions[i]
        }
        return null
    }

    function wiresAt(o)
    {
        var out = []
        for (var i = 0; i < wires.length; ++i)
            if (wires[i].a === o || wires[i].b === o)
                out.push(wires[i])
        return out
    }

    // ------------------------------------------------------------------
    // Refresh after any edit: nets, pin colours, selection, repaint.
    // layout = true when the circuit itself changed (C++ recomputes the preview).
    // ------------------------------------------------------------------
    function commit(layout)
    {
        netCache = null
        refreshPins()
        validateSelection()
        wireLayer.requestPaint()
        selectionLayer.requestPaint()
        if (layout)
            layout_changed()
    }

    function nets()
    {
        if (!netCache)
            netCache = buildNets()
        return netCache
    }

    // ------------------------------------------------------------------
    // Zoom / pan. World coordinates never change; only the view does.
    // ------------------------------------------------------------------

    // hit radius in world units that stays at least `px` screen pixels when zoomed out
    function tol(px)
    {
        return px / Math.min(zoom, 1)
    }

    function clampView()
    {
        view.contentX = Math.max(0, Math.min(view.contentWidth - view.width, view.contentX))
        view.contentY = Math.max(0, Math.min(view.contentHeight - view.height, view.contentY))
    }

    // zoom so the world point under viewport pixel (ax, ay) stays put
    function setZoom(z, ax, ay)
    {
        z = Math.max(minZoom, Math.min(maxZoom, z))
        if (ax === undefined)
        {
            ax = view.width / 2
            ay = view.height / 2
        }
        var wx = (view.contentX + ax) / zoom
        var wy = (view.contentY + ay) / zoom
        zoom = z                         // contentWidth / Height follow through their bindings
        view.contentX = wx * z - ax
        view.contentY = wy * z - ay
        clampView()
    }

    // next / previous preset (dir = +1 / -1)
    function zoomStep(dir)
    {
        var i
        if (dir > 0)
        {
            for (i = 0; i < zoomPresets.length; ++i)
                if (zoomPresets[i] > zoom + 0.001) { setZoom(zoomPresets[i]); return }
        }
        else
        {
            for (i = zoomPresets.length - 1; i >= 0; --i)
                if (zoomPresets[i] < zoom - 0.001) { setZoom(zoomPresets[i]); return }
        }
    }

    // show every gate and junction (never above 100%); empty board -> 100% at the top-left
    function zoomFit()
    {
        var x0 = Infinity, y0 = Infinity, x1 = -Infinity, y1 = -Infinity, i
        for (i = 0; i < gates.length; ++i)
        {
            x0 = Math.min(x0, gates[i].x); y0 = Math.min(y0, gates[i].y)
            x1 = Math.max(x1, gates[i].x + gates[i].width); y1 = Math.max(y1, gates[i].y + gates[i].height)
        }
        for (i = 0; i < junctions.length; ++i)
        {
            x0 = Math.min(x0, junctions[i].x); y0 = Math.min(y0, junctions[i].y)
            x1 = Math.max(x1, junctions[i].x); y1 = Math.max(y1, junctions[i].y)
        }
        if (x0 === Infinity)
        {
            zoom = 1
            view.contentX = 0
            view.contentY = 0
            return
        }
        var m = 40
        var w = x1 - x0 + 2 * m, h = y1 - y0 + 2 * m
        zoom = Math.max(minZoom, Math.min(1, view.width / w, view.height / h))
        // centre the box in the view
        view.contentX = (x0 - m) * zoom - (view.width - w * zoom) / 2
        view.contentY = (y0 - m) * zoom - (view.height - h * zoom) / 2
        clampView()
    }

    function panBy(dx, dy)
    {
        view.contentX += dx
        view.contentY += dy
        clampView()
    }

    // canvases live outside the zoomed board: map world units to their pixels
    function applyView(ctx)
    {
        ctx.translate(-view.contentX, -view.contentY)
        ctx.scale(zoom, zoom)
    }

    function repaintAll()
    {
        gridLayer.requestPaint()
        wireLayer.requestPaint()
        selectionLayer.requestPaint()
    }

    // ------------------------------------------------------------------
    // Selection
    // ------------------------------------------------------------------
    function select(kind, ref)
    {
        selected = kind ? { kind: kind, ref: ref } : null
        selectionLayer.requestPaint()
    }

    function isSelected(ref)
    {
        return selected !== null && selected.ref === ref
    }

    // drop the selection when the selected thing no longer exists (deleted / undone)
    function validateSelection()
    {
        if (!selected)
            return
        var list = selected.kind === "gate" ? gates : selected.kind === "wire" ? wires : junctions
        if (list.indexOf(selected.ref) < 0)
            select(null)
    }

    function deleteSelected()
    {
        if (!selected || activeWire || dragJunction)
            return
        if (selected.kind === "gate")
            deleteGate(selected.ref)
        else if (selected.kind === "wire")
            deleteWires([selected.ref])
        else
            deleteJunction(selected.ref)
    }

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

    // start a brand new wire (from = pin, junction, or null = starts on empty canvas)
    function beginWire(from, x, y)
    {
        var w = { a: from, ax: x, ay: y, b: null, bx: x, by: y }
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
        commit(false)
    }

    // left press on the canvas background, in priority order:
    //   free wire end -> pick it up;  junction -> move it (Shift: new wire from it);
    //   wire body -> wait (click selects, drag branches);  empty -> new wire
    function pressCanvas(x, y, shift)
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
                    if (dx * dx + dy * dy <= tol(10) * tol(10))
                    {
                        grabEnd(w, e, x, y)
                        return
                    }
                }
            }
        }

        var j = junctionAt(x, y, tol(8))
        if (j)
        {
            if (shift)
                beginWire(j, j.x, j.y)
            else
            {
                dragJunction = j
                dragJunctionX = j.x
                dragJunctionY = j.y
                pressX = x
                pressY = y
            }
            return
        }

        var hit = wireAt(x, y)
        if (hit)
        {
            pressHit = hit
            pressX = x
            pressY = y
            return
        }

        beginWire(null, x, y)
    }

    function dragCanvas(x, y)
    {
        if (activeWire)
            dragWire(x, y)
        else if (dragJunction)
        {
            dragJunction.x = dragJunctionX + x - pressX
            dragJunction.y = dragJunctionY + y - pressY
            snapPin = pinAt(dragJunction.x, dragJunction.y)
            wireLayer.requestPaint()
            selectionLayer.requestPaint()
        }
        else if (pressHit && Math.abs(x - pressX) + Math.abs(y - pressY) >= 4)
        {
            // dragging off a wire: put a junction there and draw a branch from it
            var hit = pressHit
            pressHit = null
            if (pinAt(hit.x, hit.y))
                return          // too close to a pin: a junction can't sit on a pin
            activeSplit = splitWire(hit.wire, hit.x, hit.y)
            commit(false)
            beginWire(activeSplit.junction, hit.x, hit.y)
            dragWire(x, y)
        }
    }

    function releaseCanvas(x, y)
    {
        if (activeWire)
            finishWire(x, y)
        else if (dragJunction)
        {
            var j = dragJunction
            var ox = dragJunctionX, oy = dragJunctionY
            dragJunction = null
            snapPin = null
            if (j.x === ox && j.y === oy)
            {
                select("junction", j)
                commit(false)
                return
            }
            // dropped on a pin / junction: connect there, otherwise it was just a move
            var target = junctionDropTarget(j)
            if (target)
            {
                mergeJunctionInto(j, target, ox, oy)
                return
            }
            pushUndo(function() { j.x = ox; j.y = oy }, false)
            commit(false)
        }
        else if (pressHit)
        {
            select("wire", pressHit.wire)    // plain click on a wire
            pressHit = null
        }
    }

    // right press on the canvas background: delete the junction or wire under the cursor
    function rightClickCanvas(x, y)
    {
        if (activeWire || dragJunction)
            return
        var j = junctionAt(x, y, tol(8))
        if (j)
        {
            deleteJunction(j)
            return
        }
        var hit = wireAt(x, y)
        if (hit)
            deleteWires([hit.wire])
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
        snapPin = pinAt(x, y)
        wireLayer.requestPaint()
    }

    function finishWire(x, y)
    {
        var w = activeWire
        if (!w)
            return
        activeWire = null
        snapPin = null

        var other = (activeEnd === "a") ? "b" : "a"
        var target = pinAt(x, y) || junctionAt(x, y, tol(10))
        var moved = Math.sqrt((x - pressX) * (x - pressX) + (y - pressY) * (y - pressY)) >= 4
        var before = activeBefore
        var split = activeSplit
        activeBefore = null
        activeSplit = null

        if (!moved || (target && target === w[other]))
        {
            // plain click, or dropped on the wire's own other end: cancel
            if (before)
            {
                restore(w, before)
                select("wire", w)             // click on a pin / free end selects that wire
            }
            else
            {
                wires.splice(wires.indexOf(w), 1)
                if (split)
                {
                    split.revert()
                    select("wire", split.wire)
                }
                else if (isPin(w.a))
                    select("gate", w.a.gate)  // click on a bare pin selects its gate
                else if (isJunction(w.a))
                    select("junction", w.a)
                else
                    select(null)              // click on empty canvas
            }
            commit(false)
            return
        }

        if (target)
            w[activeEnd] = target
        else
        {
            w[activeEnd] = null
            w[activeEnd + "x"] = x
            w[activeEnd + "y"] = y
        }

        if (before)
            pushUndo(function() { restore(w, before) })
        else if (split)
            pushUndo(function() { wires.splice(wires.indexOf(w), 1); split.revert() })
        else
            pushUndo(function() { wires.splice(wires.indexOf(w), 1) })

        commit(true)
    }

    // replace wire w by two wires meeting at a new junction at (x, y); returns { junction, wire, revert }
    function splitWire(w, x, y)
    {
        var j = { isJunction: true, id: nextJunctionId++, x: x, y: y }
        var idx = wires.indexOf(w)
        var w1 = { a: w.a, ax: w.ax, ay: w.ay, b: j, bx: x, by: y }
        var w2 = { a: j, ax: x, ay: y, b: w.b, bx: w.bx, by: w.by }
        wires.splice(idx, 1, w1, w2)
        junctions.push(j)
        return {
            junction: j,
            wire: w,
            revert: function()
            {
                wires.splice(wires.indexOf(w1), 1)
                wires.splice(wires.indexOf(w2), 1)
                wires.splice(idx, 0, w)
                junctions.splice(junctions.indexOf(j), 1)
            }
        }
    }

    // a pin is "connected" when its net reaches at least one other pin
    function refreshPins()
    {
        var n = nets()
        for (var i = 0; i < gates.length; ++i)
        {
            var rep = gates[i].pinRepeater
            for (var j = 0; j < rep.count; ++j)
            {
                var p = rep.itemAt(j)
                p.connected = n.pinCount(p) >= 2
            }
        }
    }

    function pinAt(x, y)
    {
        var best = null
        var bestDist = tol(14)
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

    function snapToGrid(g)
    {
        g.x = Math.max(0, Math.min(world.width - g.width, Math.round(g.x / gridSize) * gridSize))
        g.y = Math.max(0, Math.min(world.height - g.height, Math.round(g.y / gridSize) * gridSize))
    }

    // called when a tile dragged from the palette is released
    function dropGate(g)
    {
        // the ghost is scaled about its centre, so the centre is the point to map
        var v = g.parent.mapToItem(viewport, g.x + g.width / 2, g.y + g.height / 2)
        var c = g.parent.mapToItem(world, g.x + g.width / 2, g.y + g.height / 2)
        if (v.x < 0 || v.y < 0 || v.x > viewport.width || v.y > viewport.height
                || c.x < 0 || c.y < 0 || c.x > world.width || c.y > world.height)
        {
            g.destroy()          // released outside the visible canvas / board: cancel
            return
        }

        g.parent = world
        g.scale = 1
        g.x = c.x - g.width / 2
        g.y = c.y - g.height / 2
        snapToGrid(g)
        g.z = 2
        g.gateId = nextGateId++
        if (g.kind === "INPUT")
        {
            var n = nextInputIndex++
            g.label = n < 26 ? String.fromCharCode(65 + n) : "I" + n
        }
        else if (g.kind === "OUTPUT")
            g.label = "Y" + nextOutputIndex++
        gates.push(g)
        pushUndo(function()
        {
            if (g.kind === "INPUT")
                nextInputIndex--         // so the label is reused: A, B, (undo B), B
            else if (g.kind === "OUTPUT")
                nextOutputIndex--
            removeGate(g)
        })
        select("gate", g)
        commit(true)
    }

    // permanent removal (undo of a placement)
    function removeGate(g)
    {
        // free any wire end still attached to it (normally none, undo runs newest-first)
        var ends = ["a", "b"]
        for (var i = 0; i < wires.length; ++i)
        {
            for (var k = 0; k < 2; ++k)
            {
                var e = ends[k]
                if (isPin(wires[i][e]) && wires[i][e].gate === g)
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
    // Delete (right-click / Delete key). Everything goes through undo.
    // ------------------------------------------------------------------

    // hide the gate; its wires stay with loose (red) ends where the pins were
    function deleteGate(g)
    {
        if (activeWire || dragJunction)
            return
        var idx = gates.indexOf(g)
        if (idx < 0)
            return
        var detached = []
        var ends = ["a", "b"]
        for (var i = 0; i < wires.length; ++i)
        {
            for (var k = 0; k < 2; ++k)
            {
                var w = wires[i], e = ends[k]
                if (isPin(w[e]) && w[e].gate === g)
                {
                    detached.push({ wire: w, end: e, pin: w[e] })
                    w[e + "x"] = w[e].cx
                    w[e + "y"] = w[e].cy
                    w[e] = null
                }
            }
        }
        gates.splice(idx, 1)
        g.visible = false
        graveyard.push(g)

        pushUndo(function()
        {
            graveyard.splice(graveyard.indexOf(g), 1)
            g.visible = true
            gates.splice(idx, 0, g)
            for (var d = 0; d < detached.length; ++d)
                detached[d].wire[detached[d].end] = detached[d].pin
        })
        commit(true)
    }

    // take wires out of the list; returns a function that puts them back where they were
    function removeWires(list)
    {
        var recs = []
        for (var i = 0; i < list.length; ++i)
            recs.push({ wire: list[i], idx: wires.indexOf(list[i]) })
        recs.sort(function(p, q) { return p.idx - q.idx })
        for (i = recs.length - 1; i >= 0; --i)
            wires.splice(recs[i].idx, 1)
        return function()
        {
            for (var r = 0; r < recs.length; ++r)
                wires.splice(recs[r].idx, 0, recs[r].wire)
        }
    }

    function deleteWires(list)
    {
        if (activeWire || dragJunction || list.length === 0)
            return
        var putBack = removeWires(list)
        var unTidy = tidyJunctions(list)
        pushUndo(function() { unTidy(); putBack() })
        commit(true)
    }

    // after wires were removed: a junction they touched that is left with one wire turns back
    // into that wire's free end (pick-up-able, red handle); one left with none is removed.
    // Returns a function that undoes this.
    function tidyJunctions(removed)
    {
        var touched = []
        var i, k, e
        var ends = ["a", "b"]
        for (i = 0; i < removed.length; ++i)
            for (k = 0; k < 2; ++k)
            {
                e = removed[i][ends[k]]
                if (isJunction(e) && touched.indexOf(e) < 0)
                    touched.push(e)
            }

        var recs = []
        for (i = 0; i < touched.length; ++i)
        {
            var j = touched[i]
            var idx = junctions.indexOf(j)
            var att = wiresAt(j)
            if (idx < 0 || att.length > 1)
                continue
            var freed = []
            for (var w = 0; w < att.length; ++w)
                for (k = 0; k < 2; ++k)
                {
                    e = ends[k]
                    if (att[w][e] === j)
                    {
                        freed.push({ wire: att[w], end: e })
                        att[w][e + "x"] = j.x
                        att[w][e + "y"] = j.y
                        att[w][e] = null
                    }
                }
            junctions.splice(idx, 1)
            recs.push({ junction: j, idx: idx, freed: freed })
        }

        return function()
        {
            for (var r = recs.length - 1; r >= 0; --r)
            {
                junctions.splice(recs[r].idx, 0, recs[r].junction)
                for (var f = 0; f < recs[r].freed.length; ++f)
                    recs[r].freed[f].wire[recs[r].freed[f].end] = recs[r].junction
            }
        }
    }

    // junction j was dropped on a pin or another junction: its wires now end there instead.
    // (ox, oy) = where j was before the drag, for undo.
    function mergeJunctionInto(j, target, ox, oy)
    {
        var att = wiresAt(j)
        var moved = []
        var loops = []
        var ends = ["a", "b"]
        for (var i = 0; i < att.length; ++i)
        {
            for (var k = 0; k < 2; ++k)
                if (att[i][ends[k]] === j)
                {
                    moved.push({ wire: att[i], end: ends[k] })
                    att[i][ends[k]] = target
                }
            // e.g. dropped back onto the pin it comes from: the wire would loop onto itself
            if (att[i].a === target && att[i].b === target)
                loops.push(att[i])
        }
        var putBack = removeWires(loops)
        var jIdx = junctions.indexOf(j)
        junctions.splice(jIdx, 1)

        pushUndo(function()
        {
            putBack()
            for (var m = 0; m < moved.length; ++m)
                moved[m].wire[moved[m].end] = j
            j.x = ox
            j.y = oy
            junctions.splice(jIdx, 0, j)
        })
        if (isPin(target))
            select("gate", target.gate)
        else
            select("junction", target)
        commit(true)
    }

    // drop target for a dragged junction at its current position (never itself)
    function junctionDropTarget(j)
    {
        var p = pinAt(j.x, j.y)
        if (p)
            return p
        for (var i = junctions.length - 1; i >= 0; --i)
        {
            var o = junctions[i]
            var r = tol(10)
            if (o !== j && (o.x - j.x) * (o.x - j.x) + (o.y - j.y) * (o.y - j.y) <= r * r)
                return o
        }
        return null
    }

    // a junction joining exactly two wires merges them back into one; otherwise its wires go too
    function deleteJunction(j)
    {
        if (activeWire || dragJunction)
            return
        var attached = wiresAt(j)
        var jIdx = junctions.indexOf(j)
        junctions.splice(jIdx, 1)

        var merged = null
        if (attached.length === 2)
        {
            var o1 = attached[0].a === j ? "b" : "a"
            var o2 = attached[1].a === j ? "b" : "a"
            var w1 = attached[0], w2 = attached[1]
            // each wire must touch the junction with one end only, and the result must not loop onto itself
            if (w1[o1] !== j && w2[o2] !== j && !(w1[o1] && w1[o1] === w2[o2]))
                merged = { a: w1[o1], ax: w1[o1 + "x"], ay: w1[o1 + "y"],
                           b: w2[o2], bx: w2[o2 + "x"], by: w2[o2 + "y"] }
        }

        var firstIdx = attached.length > 0 ? Math.min(wires.indexOf(attached[0]), wires.indexOf(attached[attached.length - 1])) : 0
        var putBack = removeWires(attached)
        var unTidy = function() {}
        if (merged)
            wires.splice(firstIdx, 0, merged)
        else
            unTidy = tidyJunctions(attached)    // junctions at the far ends may now be dead ends

        pushUndo(function()
        {
            unTidy()
            if (merged)
                wires.splice(wires.indexOf(merged), 1)
            putBack()
            junctions.splice(jIdx, 0, j)
        })
        commit(true)
    }

    // right-click on a pin: delete every wire attached to it
    function deletePinWires(pin)
    {
        deleteWires(wiresAt(pin))
    }

    // ------------------------------------------------------------------
    // Inputs
    // ------------------------------------------------------------------
    function toggleInput(g)
    {
        g.value = !g.value
        // only an input value changed: the built circuit is still valid
        pushUndo(function()
        {
            g.value = !g.value
            input_toggled(g.label, g.value)
        }, false)
        input_toggled(g.label, g.value)
    }

    // ------------------------------------------------------------------
    // Undo / clear
    // ------------------------------------------------------------------

    // revert() undoes the action; layout = false when the circuit itself did not change (move / toggle)
    function pushUndo(revert, layout)
    {
        undoStack.push({ revert: revert, layout: layout !== false })
        undoDepth = undoStack.length
    }

    function undo()
    {
        if (activeWire || dragJunction || undoStack.length === 0)
            return
        var a = undoStack.pop()
        undoDepth = undoStack.length
        a.revert()
        commit(a.layout)
    }

    // back to the state the window had at launch
    function clearAll()
    {
        activeWire = null
        activeBefore = null
        activeSplit = null
        pressHit = null
        dragJunction = null
        snapPin = null
        selected = null
        for (var i = 0; i < gates.length; ++i)
            gates[i].destroy()
        for (i = 0; i < graveyard.length; ++i)
            graveyard[i].destroy()
        gates = []
        graveyard = []
        wires = []
        junctions = []
        undoStack = []
        undoDepth = 0
        nextGateId = 0
        nextJunctionId = 0
        nextInputIndex = 0
        nextOutputIndex = 0
        zoom = 1
        view.contentX = 0
        view.contentY = 0
        commit(true)
    }

    // ------------------------------------------------------------------
    // Netlist extraction. SimWrapper calls these three (see notes):
    //   getNets()   -> ["a", "b", "n0", ...]
    //   getInputs() -> [{ name: "A", net: "a", value: true }, ...]
    //   getGates()  -> [{ type: "NAND", inputs: ["a","b"], outputs: ["n0"] }, ...]
    //   getOutputs()-> [{ name: "Y0", net: "n0" }, ...]
    // Junctions only join nets here; they never reach C++.
    // ------------------------------------------------------------------
    function pinKey(pin)
    {
        return pin.gate.gateId + (pin.isOutput ? "o" + (pin.pinIndex - pin.gate.inCount) : "i" + pin.pinIndex)
    }

    function endKey(o)
    {
        return o.isJunction === true ? "j" + o.id : pinKey(o)
    }

    function buildNets()
    {
        var uf = {}
        function find(k)
        {
            if (!(k in uf))
                uf[k] = k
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
        for (i = 0; i < junctions.length; ++i)
            uf["j" + junctions[i].id] = "j" + junctions[i].id

        // ends joined by a wire (pin or junction on both sides) share a net
        for (i = 0; i < wires.length; ++i)
        {
            var w = wires[i]
            if (w.a && w.b)
            {
                var ra = find(endKey(w.a)), rb = find(endKey(w.b))
                if (ra !== rb)
                    uf[ra] = rb
            }
        }

        var names = {}
        var order = []
        var pins = {}       // net root -> number of pins on it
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
                pins[r] = (pins[r] || 0) + 1
                if (!(r in names))
                {
                    names[r] = "n" + n++
                    order.push(names[r])
                }
            }
        }

        return {
            all: order,
            of: function(o) { return names[find(endKey(o))] },
            root: function(o) { return find(endKey(o)) },
            pinCount: function(o) { return pins[find(endKey(o))] || 0 }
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
            if (g.kind === "INPUT" || g.kind === "OUTPUT")
                continue
            var ins = []
            var outs = []
            for (var j = 0; j < g.inCount; ++j)
                ins.push(nets.of(g.pinRepeater.itemAt(j)))
            for (j = g.inCount; j < g.inCount + g.outCount; ++j)
                outs.push(nets.of(g.pinRepeater.itemAt(j)))
            // DFF: inputs {D, CLK}, LATCH: inputs {D, EN}; both: outputs {Q, QN}
            out.push({ type: g.kind, inputs: ins, outputs: outs })
        }
        return out
    }

    function getOutputs()
    {
        var nets = buildNets()
        var out = []
        for (var i = 0; i < gates.length; ++i)
        {
            var g = gates[i]
            if (g.kind === "OUTPUT")
                out.push({ name: g.label, net: nets.of(g.pinRepeater.itemAt(0)) })
        }
        return out
    }

    // C++ -> QML: show simulation results on the OUTPUT items.
    // values = { "Y0": "1", "Y1": "0", "Y2": "?" ... }  (any string is displayed; only "1" lights the lamp)
    function setOutputs(values)
    {
        for (var i = 0; i < gates.length; ++i)
        {
            if (gates[i].kind === "OUTPUT" && gates[i].label in values)
                gates[i].level = String(values[gates[i].label])
        }
    }

    // C++ -> QML: one call per simulator update.
    // nets = { netName: "0"/"1"/"X"/"Z" }, outputs = { "Y0": "1", ... }, time = sim ticks,
    // status = "running" / "idle" / "oscillation"
    function applySimState(nets, outputs, time, status)
    {
        netValues = nets
        setOutputs(outputs)
        simTime = String(time)
        simStatus = status
        wireLayer.requestPaint()
    }

    // C++ (SandboxWindow::run_preview) pulls the whole canvas through this on every change
    // and answers with applySimState(..., status "preview"); "?" values are unevaluated.
    function getNetlist()
    {
        return { nets: getNets(), gates: getGates(), inputs: getInputs(), outputs: getOutputs() }
    }

    // colour of a net (wire or junction) given one of its attached ends
    function netColor(n, end)
    {
        if (!end || n.pinCount(end) < 2)
            return wireDisconnected
        var v = netValues[n.of(end)]
        return v === "1" ? wireOn
             : v === "0" ? wireOff
             : v === "?" ? wireUnevaluated
             : v !== undefined ? wireUnknown
             : wireConnected
    }

    // toolbar buttons (top right of the canvas)
    function toolbarClick(name)
    {
        if (name === "instant" || name === "step")
            evalMode = name
        else if (name === "next")
        {
            if (evalMode === "step")
                step_requested()
        }
        else if (name === "custom circuit")
            custom_circuit()
        else if (name === "undo")
            undo()
    }

    Shortcut
    {
        sequences: [StandardKey.Undo]
        onActivated: window.undo()
    }

    Shortcut
    {
        sequences: [StandardKey.Delete, "Backspace"]
        onActivated: window.deleteSelected()
    }

    Shortcut
    {
        sequence: "Escape"
        onActivated: window.select(null)
    }

    // zoom: Ctrl + / Ctrl - / Ctrl 0 (100%) / F (fit); arrows pan (Shift: faster)
    Shortcut { sequences: [StandardKey.ZoomIn, "Ctrl+=", "Ctrl++"]; onActivated: window.zoomStep(1) }
    Shortcut { sequences: [StandardKey.ZoomOut, "Ctrl+-"]; onActivated: window.zoomStep(-1) }
    Shortcut { sequence: "Ctrl+0"; onActivated: window.setZoom(1) }
    Shortcut { sequences: ["F", "Ctrl+Shift+F"]; onActivated: window.zoomFit() }
    Shortcut { sequence: "Left"; onActivated: window.panBy(-40, 0) }
    Shortcut { sequence: "Right"; onActivated: window.panBy(40, 0) }
    Shortcut { sequence: "Up"; onActivated: window.panBy(0, -40) }
    Shortcut { sequence: "Down"; onActivated: window.panBy(0, 40) }
    Shortcut { sequence: "Shift+Left"; onActivated: window.panBy(-200, 0) }
    Shortcut { sequence: "Shift+Right"; onActivated: window.panBy(200, 0) }
    Shortcut { sequence: "Shift+Up"; onActivated: window.panBy(0, -200) }
    Shortcut { sequence: "Shift+Down"; onActivated: window.panBy(0, 200) }

    // ------------------------------------------------------------------
    // One component for every placeable item: AND OR NOT XOR NAND DFF LATCH INPUT OUTPUT
    // ------------------------------------------------------------------
    Component
    {
        id: gateComp

        Item
        {
            id: g
            property string kind: "AND"
            property bool preview: false     // true for the icons in the palette
            property bool value: false       // INPUT only: the switch position
            property string level: "?"       // OUTPUT only: "0", "1", "X"... set by window.setOutputs()
            property string label: ""        // INPUT / OUTPUT only
            property int gateId: -1
            readonly property bool isTerminal: kind === "INPUT" || kind === "OUTPUT"
            // flip-flop / latch: inputs {D, CLK} / {D, EN}, outputs {Q, QN} (see FlipFlop.h / Latch.h)
            readonly property bool isStorage: kind === "DFF" || kind === "LATCH"
            readonly property int inCount: kind === "INPUT" ? 0 : ((kind === "NOT" || kind === "OUTPUT") ? 1 : 2)
            readonly property int outCount: kind === "OUTPUT" ? 0 : (isStorage ? 2 : 1)
            readonly property bool lit: !preview && (kind === "INPUT" ? value : level === "1")
            readonly property string caption: preview ? (kind === "INPUT" ? "IN" : "OUT")
                                                      : label + " = " + (kind === "INPUT" ? (value ? "1" : "0") : level)
            property alias pinRepeater: pins

            width: isTerminal ? 60 : (isStorage ? 100 : 80)
            height: isTerminal ? 36 : (isStorage ? 70 : 50)

            onKindChanged: art.requestPaint()
            onXChanged: { wireLayer.requestPaint(); selectionLayer.requestPaint() }
            onYChanged: { wireLayer.requestPaint(); selectionLayer.requestPaint() }

            // flip-flop / latch symbol: labeled box
            Rectangle
            {
                anchors.fill: parent
                visible: g.isStorage
                radius: 3
                color: "#3b4252"
                border.color: "#e6edf3"
                border.width: 2

                // pin labels sit inside the box, clear of the pin circles (they reach 6px in)
                Text { x: 12; y: parent.height * 0.3 - height / 2; text: "D"; color: "#c9d1d9"; font.pixelSize: 11 }
                Text
                {
                    x: 12; y: parent.height * 0.7 - height / 2
                    visible: g.kind !== "DFF"
                    text: "EN"
                    color: "#c9d1d9"; font.pixelSize: 11
                }
                // DFF clock input: the usual edge-triggered triangle
                Shape
                {
                    visible: g.kind === "DFF"
                    x: 8; y: parent.height * 0.7 - 6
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
                Text { anchors.right: parent.right; anchors.rightMargin: 12; y: parent.height * 0.3 - height / 2; text: "Q"; color: "#c9d1d9"; font.pixelSize: 11 }
                Text { anchors.right: parent.right; anchors.rightMargin: 12; y: parent.height * 0.7 - height / 2; text: "Q̅"; color: "#c9d1d9"; font.pixelSize: 11 }
                Text
                {
                    anchors.centerIn: parent
                    text: g.kind === "DFF" ? "DFF" : "LATCH"
                    color: "white"; font.pixelSize: 12; font.bold: true
                }
            }

            // gate symbol
            Canvas
            {
                id: art
                anchors.fill: parent
                visible: !g.isTerminal && !g.isStorage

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
                visible: !g.preview && window.selected !== null && window.selected.ref === g
                x: -pad
                y: -pad
                z: -1
                width: g.width + 2 * pad
                height: g.height + 2 * pad
                preferredRendererType: Shape.CurveRenderer

                ShapePath
                {
                    id: ringPath
                    strokeColor: window.selectColor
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
                drag.target: (pressedButtons & Qt.RightButton) ? null : g
                drag.minimumX: 0
                drag.maximumX: world.width - g.width
                drag.minimumY: 0
                drag.maximumY: world.height - g.height

                onPressed: (mouse) =>
                {
                    if (mouse.button === Qt.RightButton)
                    {
                        window.deleteGate(g)
                        return
                    }
                    sx = g.x
                    sy = g.y
                    window.select("gate", g)
                }
                onReleased: (mouse) =>
                {
                    if (mouse.button !== Qt.LeftButton)
                        return
                    window.snapToGrid(g)
                    if (g.x !== sx || g.y !== sy)
                    {
                        var ox = sx, oy = sy
                        window.pushUndo(function() { g.x = ox; g.y = oy }, false)
                    }
                }
                onDoubleClicked: (mouse) =>
                {
                    if (mouse.button === Qt.LeftButton && g.kind === "INPUT")
                        window.toggleInput(g)
                }
            }

            // pins: indices 0..inCount-1 are inputs, index inCount is the output (OUTPUT items have none)
            Repeater
            {
                id: pins
                model: g.inCount + g.outCount

                delegate: Rectangle
                {
                    readonly property var gate: g
                    readonly property int pinIndex: index
                    readonly property bool isOutput: index >= g.inCount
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
                    // two pins on a side sit at 30% / 70% height, a single pin at 50%
                    readonly property int sideIndex: isOutput ? index - g.inCount : index
                    readonly property int sideCount: isOutput ? g.outCount : g.inCount
                    y: (sideCount === 1 ? g.height / 2 : (sideIndex === 0 ? g.height * 0.3 : g.height * 0.7)) - 6

                    // snap hint: ring around the pin a dragged wire end / junction will connect to
                    Rectangle
                    {
                        anchors.centerIn: parent
                        width: 22
                        height: 22
                        radius: 11
                        color: "transparent"
                        border.color: window.selectColor
                        border.width: 2
                        visible: window.snapPin === parent
                    }

                    // left: draw / pick up a wire (Shift: always a new one); right: delete its wires
                    MouseArea
                    {
                        anchors.fill: parent
                        anchors.margins: -5
                        enabled: !g.preview
                        acceptedButtons: Qt.LeftButton | Qt.RightButton

                        onPressed: (mouse) =>
                        {
                            if (mouse.button === Qt.RightButton)
                            {
                                window.deletePinWires(parent)
                                return
                            }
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
                            if (mouse.button !== Qt.LeftButton)
                                return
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

            ColumnLayout
            {
                anchors.fill: parent
                anchors.margins: 12
                spacing: 8

                Text
                {
                    text: "Gates"
                    color: "white"
                    font.pixelSize: 16
                    font.bold: true
                }

                Repeater
                {
                    model: ["AND", "OR", "NOT", "XOR", "NAND", "DFF", "LATCH", "INPUT", "OUTPUT"]

                    delegate: Rectangle
                    {
                        id: tile
                        Layout.fillWidth: true
                        Layout.preferredHeight: 54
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
                            // big symbols (DFF / LATCH) are shrunk to fit the slot
                            var s = Math.min(1, slot.width / icon.width, slot.height / icon.height)
                            icon.transformOrigin = Item.TopLeft
                            icon.scale = s
                            icon.x = slot.width - icon.width * s
                            icon.y = (slot.height - icon.height * s) / 2
                        }

                        // dragging a tile spawns a real item that follows the mouse
                        MouseArea
                        {
                            property var ghost: null

                            anchors.fill: parent

                            onPressed: (mouse) =>
                            {
                                var p = mapToItem(window.contentItem, mouse.x, mouse.y)
                                // drawn at the canvas zoom so it matches what lands (scales about its centre)
                                ghost = gateComp.createObject(window.contentItem, { kind: modelData, z: 100, scale: window.zoom })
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

                RowLayout
                {
                    Layout.fillWidth: true
                    spacing: 8

                    //submit button: builds the circuit in the event simulator and runs it (instant / step)
                    Rectangle
                    {
                        id: customButton
                        Layout.fillWidth: true
                        Layout.preferredHeight: 40
                        color: "darkgray"
                        Text { anchors.centerIn: parent; text: "submit" }

                        MouseArea
                        {
                            anchors.fill: parent
                            onClicked: window.user_submit(getNets(), getGates(), getInputs(), getOutputs(), evalMode)
                        }
                    }
                    //clear button: removes everything and resets the sandbox to its launch state
                    Rectangle
                    {
                        id: clearButton
                        Layout.fillWidth: true
                        Layout.preferredHeight: 40
                        color: "darkgray"
                        Text { anchors.centerIn: parent; text: "clear" }

                        MouseArea
                        {
                            anchors.fill: parent
                            onClicked: window.clearAll()
                        }
                    }
                }
            }
        }
        // --- Canvas: where gates get placed, wired, and simulated ---
        // viewport (fixed, unscaled) holds: board background + wire canvases (drawn with the view
        // transform so they stay sharp), the Flickable with the zoomed board, and the overlays.
        Rectangle
        {
            id: viewport
            Layout.fillWidth: true
            Layout.fillHeight: true
            color: "#1e2127"
            clip: true

            // board background: area outside the board is darker, dot grid when zoomed in enough
            Canvas
            {
                id: gridLayer
                anchors.fill: parent

                onPaint:
                {
                    var ctx = getContext("2d")
                    ctx.reset()
                    ctx.fillStyle = "#16181d"
                    ctx.fillRect(0, 0, width, height)
                    ctx.save()
                    window.applyView(ctx)
                    ctx.fillStyle = "#1e2127"
                    ctx.fillRect(0, 0, window.boardWidth, window.boardHeight)
                    if (window.zoom >= 0.5)
                    {
                        var step = 20
                        var s = 1.5 / window.zoom          // ~1.5px dots on screen
                        var x0 = Math.max(0, Math.floor(view.contentX / window.zoom / step) * step)
                        var y0 = Math.max(0, Math.floor(view.contentY / window.zoom / step) * step)
                        var x1 = Math.min(window.boardWidth, (view.contentX + width) / window.zoom)
                        var y1 = Math.min(window.boardHeight, (view.contentY + height) / window.zoom)
                        ctx.fillStyle = "#2d333b"
                        for (var x = x0; x <= x1; x += step)
                            for (var y = y0; y <= y1; y += step)
                                ctx.fillRect(x - s / 2, y - s / 2, s, s)
                    }
                    ctx.restore()
                }
            }

            // glow under the selected wire's whole net (below the wires so their colours stay readable)
            Canvas
            {
                id: selectionLayer
                anchors.fill: parent

                property real pulse: 0
                readonly property bool active: window.selected !== null && window.selected.kind !== "gate"

                onPulseChanged: requestPaint()

                SequentialAnimation on pulse
                {
                    running: selectionLayer.active
                    loops: Animation.Infinite
                    NumberAnimation { from: 0; to: 1; duration: 650; easing.type: Easing.InOutSine }
                    NumberAnimation { from: 1; to: 0; duration: 650; easing.type: Easing.InOutSine }
                }

                onPaint:
                {
                    var ctx = getContext("2d")
                    ctx.reset()
                    ctx.clearRect(0, 0, width, height)
                    if (!active)
                        return

                    var n = window.nets()
                    var sel = window.selected
                    // the net is identified by any attached end of the selection
                    var anchor = sel.kind === "junction" ? sel.ref : (sel.ref.a || sel.ref.b)
                    var root = anchor ? n.root(anchor) : null

                    ctx.save()
                    window.applyView(ctx)
                    ctx.strokeStyle = window.selectColor
                    ctx.fillStyle = window.selectColor
                    ctx.globalAlpha = 0.25 + 0.4 * pulse
                    ctx.lineWidth = 9 + 6 * pulse
                    ctx.lineCap = "round"
                    ctx.lineJoin = "round"

                    var i, w
                    for (i = 0; i < window.wires.length; ++i)
                    {
                        w = window.wires[i]
                        var inNet = (w === sel.ref)
                                 || (root !== null && ((w.a && n.root(w.a) === root) || (w.b && n.root(w.b) === root)))
                        if (inNet)
                            window.strokeRoute(ctx, window.routeOf(w))
                    }
                    for (i = 0; i < window.junctions.length; ++i)
                    {
                        var j = window.junctions[i]
                        if (j === sel.ref || (root !== null && n.root(j) === root))
                        {
                            ctx.beginPath()
                            ctx.arc(j.x, j.y, 8 + 4 * pulse, 0, 2 * Math.PI)
                            ctx.fill()
                        }
                    }
                    ctx.restore()
                }
            }

            // all wires are painted here (above the background, below the gates)
            Canvas
            {
                id: wireLayer
                anchors.fill: parent

                onPaint:
                {
                    var ctx = getContext("2d")
                    ctx.reset()
                    ctx.clearRect(0, 0, width, height)
                    ctx.save()
                    window.applyView(ctx)
                    ctx.lineWidth = Math.max(4, 1.5 / window.zoom)   // never thinner than 1.5px on screen
                    ctx.lineCap = "round"
                    ctx.lineJoin = "miter"
                    var n = window.nets()
                    var i
                    for (i = 0; i < window.wires.length; ++i)
                    {
                        var w = window.wires[i]
                        var col = (w.a && w.b) ? window.netColor(n, w.a) : window.wireDisconnected
                        ctx.strokeStyle = col
                        ctx.fillStyle = col

                        var pts = window.routeOf(w)
                        window.strokeRoute(ctx, pts)

                        // free ends get a handle: that is where the wire can be picked up again
                        var A = pts[0], B = pts[pts.length - 1]
                        if (!w.a) { ctx.beginPath(); ctx.arc(A.x, A.y, 6, 0, 2 * Math.PI); ctx.fill() }
                        if (!w.b) { ctx.beginPath(); ctx.arc(B.x, B.y, 6, 0, 2 * Math.PI); ctx.fill() }
                    }

                    // junction dots, coloured like their net
                    for (i = 0; i < window.junctions.length; ++i)
                    {
                        var j = window.junctions[i]
                        ctx.fillStyle = window.netColor(n, j)
                        ctx.beginPath()
                        ctx.arc(j.x, j.y, 5, 0, 2 * Math.PI)
                        ctx.fill()
                    }
                    ctx.restore()
                }
            }

            // the zoomed board. Not interactive: only the scrollbars / keys / code scroll it,
            // so left-drags keep drawing wires and moving gates.
            Flickable
            {
                id: view
                anchors.fill: parent
                interactive: false
                boundsBehavior: Flickable.StopAtBounds
                contentWidth: window.boardWidth * window.zoom
                contentHeight: window.boardHeight * window.zoom

                onContentXChanged: window.repaintAll()
                onContentYChanged: window.repaintAll()
                onWidthChanged: { window.clampView(); window.repaintAll() }
                onHeightChanged: { window.clampView(); window.repaintAll() }

                ScrollBar.horizontal: ScrollBar { policy: ScrollBar.AlwaysOn }
                ScrollBar.vertical: ScrollBar { policy: ScrollBar.AlwaysOn }

                // world: fixed board in world units; Qt scales it on screen, so every coordinate
                // in the logic above (pins, routes, mapToItem(world, ...)) is zoom-independent
                Item
                {
                    id: world
                    width: window.boardWidth
                    height: window.boardHeight
                    transformOrigin: Item.TopLeft
                    scale: window.zoom

                    // background: left press + drag draws / branches / moves wires,
                    // right press deletes, middle-drag pans the view
                    MouseArea
                    {
                        anchors.fill: parent
                        acceptedButtons: Qt.LeftButton | Qt.RightButton | Qt.MiddleButton

                        onPressed: (mouse) =>
                        {
                            if (mouse.button === Qt.MiddleButton)
                            {
                                var v = mapToItem(viewport, mouse.x, mouse.y)
                                window.panning = true
                                window.panLastX = v.x
                                window.panLastY = v.y
                            }
                            else if (mouse.button === Qt.RightButton)
                                window.rightClickCanvas(mouse.x, mouse.y)
                            else
                                window.pressCanvas(mouse.x, mouse.y, (mouse.modifiers & Qt.ShiftModifier) !== 0)
                        }
                        onPositionChanged: (mouse) =>
                        {
                            if (window.panning)
                            {
                                var v = mapToItem(viewport, mouse.x, mouse.y)
                                window.panBy(window.panLastX - v.x, window.panLastY - v.y)
                                window.panLastX = v.x
                                window.panLastY = v.y
                            }
                            else
                                window.dragCanvas(mouse.x, mouse.y)
                        }
                        onReleased: (mouse) =>
                        {
                            if (mouse.button === Qt.MiddleButton)
                                window.panning = false
                            else if (mouse.button === Qt.LeftButton)
                                window.releaseCanvas(mouse.x, mouse.y)
                        }
                    }
                }
            }

            // wheel: Ctrl+wheel zooms around the cursor, plain wheel scrolls (Shift: sideways)
            WheelHandler
            {
                target: null
                onWheel: (event) =>
                {
                    var dy = event.angleDelta.y, dx = event.angleDelta.x
                    if (event.modifiers & Qt.ControlModifier)
                    {
                        if (dy !== 0)
                            window.setZoom(window.zoom * Math.pow(1.0015, dy), point.position.x, point.position.y)
                    }
                    else if (event.modifiers & Qt.ShiftModifier)
                        window.panBy(-dy, 0)
                    else
                        window.panBy(-dx, -dy)
                }
            }

            // controls cheat-sheet (bottom left)
            Text
            {
                anchors.left: parent.left
                anchors.bottom: parent.bottom
                anchors.leftMargin: 8
                anchors.bottomMargin: 18
                z: 5
                color: "#6e7681"
                font.pixelSize: 11
                text: "drag: wire  ·  drag from a wire: branch (junction)  ·  Shift+drag pin/junction: extra wire\n"
                    + "click: select  ·  right-click / Del: delete  ·  double-click input: toggle  ·  Esc: deselect  ·  Ctrl+Z: undo\n"
                    + "zoom: buttons / Ctrl +/- / Ctrl+0 / F fit / Ctrl+wheel  ·  pan: scrollbars / arrows / middle-drag"
            }

            // zoom bar (bottom right): - [slider] + [100%] [fit]
            Rectangle
            {
                anchors.right: parent.right
                anchors.bottom: parent.bottom
                anchors.rightMargin: 18
                anchors.bottomMargin: 18
                z: 5
                width: zoomRow.width + 12
                height: 36
                radius: 4
                color: "#2b2f38"
                opacity: 0.95

                Row
                {
                    id: zoomRow
                    anchors.centerIn: parent
                    spacing: 6

                    Repeater
                    {
                        model: ["−"]
                        delegate: zoomButton
                    }

                    Slider
                    {
                        id: zoomSlider
                        anchors.verticalCenter: parent.verticalCenter
                        width: 120
                        // log scale: 100% sits in the middle-ish and both halves feel even
                        from: Math.log(window.minZoom)
                        to: Math.log(window.maxZoom)
                        onMoved: window.setZoom(Math.exp(value))
                    }
                    Binding
                    {
                        target: zoomSlider
                        property: "value"
                        value: Math.log(window.zoom)
                        when: !zoomSlider.pressed
                    }

                    Repeater
                    {
                        model: ["+", Math.round(window.zoom * 100) + "%", "fit"]
                        delegate: zoomButton
                    }
                }

                Component
                {
                    id: zoomButton

                    Rectangle
                    {
                        anchors.verticalCenter: parent ? parent.verticalCenter : undefined
                        width: modelData.length > 1 ? 46 : 26
                        height: 26
                        radius: 4
                        color: zma.containsMouse ? "#4a5160" : "#3a404c"

                        Text
                        {
                            anchors.centerIn: parent
                            text: modelData
                            color: "white"
                            font.pixelSize: modelData.length > 1 ? 12 : 16
                        }

                        MouseArea
                        {
                            id: zma
                            anchors.fill: parent
                            hoverEnabled: true
                            onClicked:
                            {
                                if (modelData === "+")
                                    window.zoomStep(1)
                                else if (modelData === "−")
                                    window.zoomStep(-1)
                                else if (modelData === "fit")
                                    window.zoomFit()
                                else
                                    window.setZoom(1)     // the percentage label resets to 100%
                            }
                        }
                    }
                }
            }

            // toolbar: evaluation mode (instant / step), next (step mode only), custom circuit (placeholder), undo
            Row
            {
                anchors.top: parent.top
                anchors.right: parent.right
                anchors.margins: 10
                anchors.rightMargin: 18
                spacing: 8
                z: 5

                // simulation time / status of the last update
                Text
                {
                    anchors.verticalCenter: parent.verticalCenter
                    visible: window.simStatus !== ""
                    text: (window.simTime !== "" ? "t = " + window.simTime + "  " : "") + window.simStatus
                    color: window.simStatus === "oscillation" ? "#f85149" : "#c9d1d9"
                }

                Repeater
                {
                    model: ["instant", "step", "next", "custom circuit", "undo"]

                    delegate: Rectangle
                    {
                        readonly property bool isMode: modelData === "instant" || modelData === "step"

                        visible: modelData !== "next" || window.evalMode === "step"
                        width: modelData === "custom circuit" ? 110 : 70
                        height: 30
                        radius: 4
                        color: (isMode && window.evalMode === modelData) ? "#2f6feb" : "#3a404c"
                        opacity: (modelData === "undo" && window.undoDepth === 0) ? 0.4 : 1.0

                        Text { anchors.centerIn: parent; text: modelData; color: "white" }

                        MouseArea
                        {
                            anchors.fill: parent
                            onClicked: window.toolbarClick(modelData)
                        }
                    }
                }
            }
        }
    }
    onZoomChanged: repaintAll()
    minimumWidth: window.Layout.minimumWidth
    minimumHeight: window.Layout.minimumHeight
}
