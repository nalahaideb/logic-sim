import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import "geometry.js" as Geometry
import "parts.js" as Parts

/**
 * @file Sandbox.qml
 * @brief The Sandbox window: canvas state and logic (wiring, undo, nets, custom circuits),
 *        the zoomable board, and the overlays. With @c editorMode it is the custom circuit editor.
 *
 * SandboxWindow (C++) loads it, listens to its signals and calls its functions; the names it
 * relies on are checked by tst_integration's contract test. The sidebar, part symbol, settings
 * box, zoom bar and toolbar are separate files that reach back through their @c sandbox property.
 */
ApplicationWindow
{
    id: window
    width: 1000
    height: 720
    visible: true
    title: editorMode ? "Custom circuit: " + (editName !== "" ? editName : "new") : "Sandbox"
    // the editor window locks the sandbox while it is open
    modality: editorMode ? Qt.ApplicationModal : Qt.NonModal

    signal user_submit(var nets, var gates, var inputs, var outputs, string mode)
    signal custom_circuit()   // "custom circuit" / "+ new": open the custom circuit editor
    signal layout_changed()   // emitted when wiring or the gate set changes (results go stale)
    signal input_toggled(string name, bool value)   // an INPUT switch was flipped
    signal step_requested()   // "next" button in step mode
    signal edit_circuit(string name)     // Custom section: right-click a tile -> Edit...
    signal delete_circuit(string name)   // Custom section: right-click a tile -> Delete...
    // editor mode only: Done (ports in pin order as [{ name, net }], netlist = getNetlist(),
    // layout = exportLayout()) and Cancel
    signal editor_done(string name, var inputs, var outputs, var netlist, var layout)
    signal editor_cancel()

    // ------------------------------------------------------------------
    // Custom circuits. The same file runs as the sandbox and, with editorMode, as the custom
    // circuit editor window (opened by SandboxWindow::open_editor). INPUT / OUTPUT items are the
    // circuit's ports there; their pin order on the finished part is top to bottom.
    // ------------------------------------------------------------------
    property bool editorMode: false
    property string editName: ""        // circuit being edited ("" = new one)
    property var customLibrary: ({})    // { name: { inputs: [ports], outputs: [ports], deps: [names] } }
    property string circuitsDir: ""     // where the JSON files live (tooltip in the Custom section)
    property int layoutVersion: 0       // bumped by commit(), lets bindings follow canvas edits
    property string message: ""         // timed notice (showMessage)
    // editor: "" when Done may be pressed, else what is missing (re-evaluated on every canvas change)
    readonly property string editorHint: editorMode ? (layoutVersion, customLibrary, editorProblem(circuitName)) : ""
    property string circuitName: editName   // editor: the name field (Toolbar writes it)

    // ------------------------------------------------------------------
    // Stable handles for the child components and the tests (instead of element ids)
    // ------------------------------------------------------------------
    readonly property Item board: world             // the zoomed board; part coordinates live here
    readonly property Item viewportItem: viewport   // the unscaled canvas area
    readonly property Flickable boardView: view     // scroll position of the board
    // the part the settings box edits: a selected part that has settings, else null
    readonly property var settingsPart: (selected && selected.kind === "gate" && hasSettings(selected.ref.kind))
                                        ? selected.ref : null

    onClosing: (close) =>
    {
        // closing the editor window = Cancel (with the unsaved-changes question)
        if (editorMode)
        {
            close.accepted = false
            requestCancel()
        }
    }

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

    // last values from C++ (applySimState): the submitted simulation, or the preview after each change
    property var netValues: ({})    // { "a": "1", "n0": "0", ... }
    property string simTime: ""
    property string simStatus: ""

    // ------------------------------------------------------------------
    // Wire ends: a pin item, a junction object, or null (free end at ax/ay or bx/by)
    // ------------------------------------------------------------------
    /// True for a junction object (a wire end that joins several wires).
    function isJunction(o)
    {
        return !!o && o.isJunction === true
    }

    /// True for a pin item (any non-null wire end that isn't a junction).
    function isPin(o)
    {
        return !!o && o.isJunction !== true
    }

    /**
     * @brief Board position of one end of a wire.
     * @param w A wire.
     * @param e @c "a" or @c "b".
     * @return <tt>{ x, y }</tt>: the pin's centre, the junction, or the stored free-end point.
     */
    function endPos(w, e)
    {
        var o = w[e]
        if (!o)
            return { x: w[e + "x"], y: w[e + "y"] }
        if (o.isJunction === true)
            return { x: o.x, y: o.y }
        return { x: o.cx, y: o.cy }
    }

    /**
     * @brief Direction a wire leaves this end: +1 right (output pin), -1 left (input pin),
     *        0 any (junction / free end). Drives the routing stubs.
     */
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
    /**
     * @brief The wire's drawn route: an orthogonal polyline <tt>[{ x, y }, ...]</tt> from end @c a to end @c b.
     *
     * Routes are computed from the output-like end (geometry.js routePts), so a wire looks the
     * same whichever way it was drawn. Painting, hit-testing and junction placement all use this.
     */
    function routeOf(w)
    {
        var A = endPos(w, "a"), B = endPos(w, "b")
        var da = endDir(w.a), db = endDir(w.b)
        var ga = isPin(w.a) ? w.a.gate : null
        var gb = isPin(w.b) ? w.b.gate : null
        // route from the "source-like" end: output pins first, directed ends before free ones
        if ((da === 0 && db !== 0) || (da === -1 && db === 1))
            return Geometry.simplify(Geometry.routePts(B, db, gb, A, da, ga, pinStub, detourMargin).reverse())
        return Geometry.simplify(Geometry.routePts(A, da, ga, B, db, gb, pinStub, detourMargin))
    }

    /**
     * @brief The wire whose drawn route passes within 6 screen px (see tol()) of a board point.
     * @return <tt>{ wire, x, y }</tt> with the closest point on that route, or null.
     */
    function wireAt(x, y)
    {
        var best = null
        var bestDist = tol(6)
        for (var i = wires.length - 1; i >= 0; --i)
        {
            var pts = routeOf(wires[i])
            for (var k = 1; k < pts.length; ++k)
            {
                var c = Geometry.segClosest(pts[k - 1], pts[k], x, y)
                if (c.d < bestDist)
                {
                    best = { wire: wires[i], x: c.x, y: c.y }
                    bestDist = c.d
                }
            }
        }
        return best
    }

    /// The junction within @p radius (board units) of (x, y), newest first, or null.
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

    /// Every wire with an end on @p o (a pin or a junction).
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
    /**
     * @brief Refresh after any edit: nets, pin colours, selection, repaint. Every edit ends here.
     * @param layout True when the circuit itself changed: emits @c layout_changed, so C++ recomputes
     *               the preview and drops a submitted simulation. False for moves / toggles / selection.
     */
    function commit(layout)
    {
        layoutVersion++
        netCache = null
        refreshPins()
        validateSelection()
        wireLayer.requestPaint()
        selectionLayer.requestPaint()
        if (layout)
            layout_changed()
    }

    /// buildNets() of the current canvas, cached until the next commit().
    function nets()
    {
        if (!netCache)
            netCache = buildNets()
        return netCache
    }

    // ------------------------------------------------------------------
    // Zoom / pan. World coordinates never change; only the view does.
    // ------------------------------------------------------------------

    /**
     * @brief A hit radius in board units that stays at least @p px screen pixels when zoomed out
     *        (unchanged when zoomed in).
     */
    function tol(px)
    {
        return px / Math.min(zoom, 1)
    }

    /// Keeps the scroll position inside the board.
    function clampView()
    {
        view.contentX = Math.max(0, Math.min(view.contentWidth - view.width, view.contentX))
        view.contentY = Math.max(0, Math.min(view.contentHeight - view.height, view.contentY))
    }

    /**
     * @brief Zooms so the board point under viewport pixel (ax, ay) stays put.
     * @param z  New zoom, clamped to [minZoom, maxZoom].
     * @param ax Anchor in viewport pixels; omitted = the centre of the view.
     * @param ay See @p ax.
     */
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

    /// Next (@p dir = +1) / previous (-1) zoom preset, around the centre of the view.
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

    /// Shows every part and junction (never above 100%); an empty board goes to 100% at the top-left.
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

    /**
     * @brief Prepares a canvas context for drawing in board units.
     *
     * The wire canvases live outside the zoomed board (so they stay sharp), so they apply the
     * scroll offset and zoom themselves.
     */
    function applyView(ctx)
    {
        ctx.translate(-view.contentX, -view.contentY)
        ctx.scale(zoom, zoom)
    }

    /// A part moved (drag / undo): its wires and the selection glow follow.
    function partMoved()
    {
        wireLayer.requestPaint()
        selectionLayer.requestPaint()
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

    /// Drops the selection when the selected thing no longer exists (deleted / undone).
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
    /// Copy of a wire's ends, for restore() (undo of an end being moved).
    function snap(w)
    {
        return { a: w.a, ax: w.ax, ay: w.ay, b: w.b, bx: w.bx, by: w.by }
    }

    function restore(w, s)
    {
        w.a = s.a; w.ax = s.ax; w.ay = s.ay
        w.b = s.b; w.bx = s.bx; w.by = s.by
    }

    /**
     * @brief Starts a brand new wire whose @c b end follows the mouse.
     * @param from The fixed @c a end: a pin, a junction, or null (starts on empty canvas at x, y).
     */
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

    /**
     * @brief Picks up one end of an existing wire; the end follows the mouse until released.
     *        The previous state is kept so a plain click (or dropping it back) restores it.
     * @param w   The wire.
     * @param end @c "a" or @c "b".
     * @param x   Mouse position (board units).
     * @param y   See @p x.
     */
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

    /**
     * @brief Left press on the canvas background (board units), in priority order:
     *
     * 1. a free wire end: pick it up (grabEnd());
     * 2. a junction: move it, or with Shift draw a new wire from it;
     * 3. a wire body: wait; a click selects the wire, a drag branches it (dragCanvas());
     * 4. empty canvas: start a new wire (a click without dragging deselects instead).
     */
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

    /**
     * @brief Mouse moved with the left button down: drags the active wire end or junction, or turns
     *        a press on a wire body into a junction plus a new branch (never on a pin).
     */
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

    /**
     * @brief Left release: finishes a wire, drops a junction (onto a pin / junction = connect,
     *        elsewhere = move), or selects the clicked wire.
     */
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

    /// Right press on the canvas background: deletes the junction or wire under the cursor.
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

    /**
     * @brief Press on a pin: grabs the newest wire end attached to it, otherwise draws a new wire.
     * @param forceNew Shift held: always a new wire (for several wires from one pin).
     */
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

    /// Moves the active wire end (and the snap ring on the pin it would connect to).
    function dragWire(x, y)
    {
        if (!activeWire)
            return
        activeWire[activeEnd + "x"] = x
        activeWire[activeEnd + "y"] = y
        snapPin = pinAt(x, y)
        wireLayer.requestPaint()
    }

    /**
     * @brief Releases the active wire end at (x, y).
     *
     * - Dropped on a pin or junction: connects there.
     * - Plain click, or dropped on its own other end: cancelled. A grabbed end goes back, a new
     *   wire disappears, a fresh junction split is undone; the click selects instead.
     * - Anywhere else: stays as a free (red) end.
     *
     * Every completed change is one undo step.
     */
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

    /**
     * @brief Replaces wire @p w by two wires meeting at a new junction at (x, y).
     * @return <tt>{ junction, wire, revert }</tt>: the junction, the original wire, and a function
     *         that puts the original wire back.
     */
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

    // ------------------------------------------------------------------
    // Part catalogue. partSpec() is the single source of every part's pins (in the core's
    // pin order), title and size; params hold the per-part settings (bits, mux inputs, ...).
    // ------------------------------------------------------------------
    readonly property var simpleKinds: ["AND", "NAND", "OR", "NOR", "XOR", "XNOR", "NOT", "BUF"]
    readonly property var complexKinds: ["ADDER", "MUX", "SHIFTER", "REGISTER", "DFF", "TFF", "JKFF", "SRFF", "LATCH"]
    readonly property var shiftOps: ["SLL", "SRL", "SRA", "ROL", "ROR"]
    readonly property int maxPins: 32     // pin pool of parts whose pins can change (see the pins Repeater)

    /**
     * @brief Default settings of a kind (parts.js).
     *
     * The catalogue lives in parts.js; partSpec() below reads customLibrary here, so bindings
     * on it follow library changes.
     */
    function defaultParams(kind)
    {
        return Parts.defaultParams(kind)
    }

    /**
     * @brief Pins, title and size of a part (parts.js partSpec with the custom library).
     * @return <tt>{ ins, outs, title, box, width, height, params }</tt>; pins in the core's pin order.
     */
    function partSpec(kind, params)
    {
        return Parts.partSpec(kind, params, customLibrary)
    }

    /// Does this kind have anything for the settings box to show? (INPUT / OUTPUT: the port name, editor only.)
    function hasSettings(kind)
    {
        if (kind === "CUSTOM")
            return false
        if (kind === "INPUT" || kind === "OUTPUT")
            return editorMode           // port name
        return Object.keys(defaultParams(kind)).length > 0
    }

    /// The active pin of part @p g called @p label ("B0", "COUT", ...), or null.
    function pinByLabel(g, label)
    {
        for (var j = 0; j < g.inCount + g.outCount; ++j)
        {
            var p = g.pinRepeater.itemAt(j)
            if (p.pinLabel === label)
                return p
        }
        return null
    }

    /**
     * @brief Changes a part's settings (one undo step).
     *
     * Pin objects are never recreated (fixed pool), and every wire end on the part follows its
     * pin @e label: B0 stays on B0 even when the pin moves. Ends whose label no longer exists
     * come loose where the pin was. Undo re-applies the old settings the same way.
     */
    function setParams(g, params)
    {
        if (activeWire || dragJunction)
            return
        var recs = []
        var ends = ["a", "b"]
        for (var i = 0; i < wires.length; ++i)
            for (var k = 0; k < 2; ++k)
            {
                var o = wires[i][ends[k]]
                if (isPin(o) && o.gate === g)
                    recs.push({ wire: wires[i], end: ends[k], label: o.pinLabel, x: o.cx, y: o.cy })
            }
        var old = g.params
        applyParams(g, params, recs)
        pushUndo(function() { applyParams(g, old, recs) })
        commit(true)
    }

    /**
     * @brief setParams() worker: sets @p params and re-points the recorded wire ends by label.
     * @param recs Wire ends recorded before the change: <tt>[{ wire, end, label, x, y }]</tt>.
     */
    function applyParams(g, params, recs)
    {
        g.params = params
        for (var r = 0; r < recs.length; ++r)
        {
            var pin = pinByLabel(g, recs[r].label)
            if (pin)
                recs[r].wire[recs[r].end] = pin
            else
            {
                recs[r].wire[recs[r].end + "x"] = recs[r].x
                recs[r].wire[recs[r].end + "y"] = recs[r].y
                recs[r].wire[recs[r].end] = null
            }
        }
    }

    /// Recolours pins: a pin is "connected" when its net reaches at least one other pin.
    function refreshPins()
    {
        var n = nets()
        for (var i = 0; i < gates.length; ++i)
        {
            var rep = gates[i].pinRepeater
            for (var j = 0; j < gates[i].inCount + gates[i].outCount; ++j)
            {
                var p = rep.itemAt(j)
                p.connected = n.pinCount(p) >= 2
            }
        }
    }

    /// The active pin nearest to (x, y) within tol(14), or null.
    function pinAt(x, y)
    {
        var best = null
        var bestDist = tol(14)
        for (var i = 0; i < gates.length; ++i)
        {
            var rep = gates[i].pinRepeater
            for (var j = 0; j < gates[i].inCount + gates[i].outCount; ++j)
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

    /// Snaps a part's position to the grid and keeps it on the board.
    function snapToGrid(g)
    {
        g.x = Math.max(0, Math.min(world.width - g.width, Math.round(g.x / gridSize) * gridSize))
        g.y = Math.max(0, Math.min(world.height - g.height, Math.round(g.y / gridSize) * gridSize))
    }

    /**
     * @brief Places a part dragged from the palette (or created by createPart()).
     *
     * Uses the part's centre; released outside the visible canvas, the part is destroyed instead.
     * Otherwise it is moved onto the board, snapped, labelled (INPUT / OUTPUT), selected, and
     * the placement becomes one undo step.
     */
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
        if (g.kind === "INPUT" || g.kind === "OUTPUT")
            g.label = nextLabel(g.kind)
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

    /**
     * @brief Next free INPUT ("A", "B", ..., "I26") / OUTPUT ("Y0", ...) label, skipping labels in use
     *        (ports can be renamed in the editor, and loaded layouts bring their own labels).
     */
    function nextLabel(kind)
    {
        var used = {}
        for (var i = 0; i < gates.length; ++i)
            used[gates[i].label.toLowerCase()] = true
        for (;;)
        {
            var label
            if (kind === "INPUT")
            {
                var n = nextInputIndex++
                label = n < 26 ? String.fromCharCode(65 + n) : "I" + n
            }
            else
                label = "Y" + nextOutputIndex++
            if (!used[label.toLowerCase()])
                return label
        }
    }

    /// Permanently removes a part (undo of a placement); wire ends still on it come loose.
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

    /**
     * @brief Deletes a part (one undo step); its wires stay, with loose (red) ends where the pins were.
     *
     * Soft delete: the part is hidden and kept in @c graveyard, so undo can bring it back with
     * every wire re-attached. clearAll() destroys the graveyard.
     */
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

    /**
     * @brief Takes wires out of the canvas.
     * @return A function that puts them back where they were (for an undo closure).
     */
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

    /// Deletes wires (one undo step); junctions they leave as dead ends are tidied (tidyJunctions()).
    function deleteWires(list)
    {
        if (activeWire || dragJunction || list.length === 0)
            return
        var putBack = removeWires(list)
        var unTidy = tidyJunctions(list)
        pushUndo(function() { unTidy(); putBack() })
        commit(true)
    }

    /**
     * @brief After wires were removed: a junction they touched that is left with one wire turns
     *        back into that wire's free end (pick-up-able, red handle); one left with none is removed.
     * @param removed The wires that were removed.
     * @return A function that undoes this.
     */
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

    /**
     * @brief Junction @p j was dropped on a pin or another junction: its wires now end there
     *        instead (one undo step). Wires that would loop onto @p target itself are removed.
     * @param ox Where @p j was before the drag, for undo.
     * @param oy See @p ox.
     */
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

    /// Drop target for a dragged junction at its current position: a pin, another junction, or null.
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

    /**
     * @brief Deletes a junction (one undo step). A junction joining exactly two wires merges them
     *        back into one; otherwise its wires go too.
     */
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

    /// Right-click on a pin: deletes every wire attached to it.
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

    /**
     * @brief Records an undo step.
     * @param revert Function that undoes the action.
     * @param layout False when the circuit itself did not change (move / toggle), so undoing it
     *               does not invalidate a submitted simulation; default true.
     */
    function pushUndo(revert, layout)
    {
        undoStack.push({ revert: revert, layout: layout !== false })
        undoDepth = undoStack.length
    }

    /// Undoes the newest step (not while a wire or junction is being dragged).
    function undo()
    {
        if (activeWire || dragJunction || undoStack.length === 0)
            return
        var a = undoStack.pop()
        undoDepth = undoStack.length
        a.revert()
        commit(a.layout)
    }

    /// Back to the state the window had at launch: empty canvas, no undo, 100% zoom.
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
    // Netlist extraction. C++ pulls everything at once through getNetlist():
    //   nets    ["a", "b", "n0", ...]
    //   gates   [{ type: "NAND", inputs: ["a","b"], outputs: ["n0"], params: {...} }, ...]
    //           (CUSTOM parts also carry pins: { portName: net })
    //   inputs  [{ name: "A", net: "a", value: true }, ...]
    //   outputs [{ name: "Y0", net: "n0" }, ...]
    // Each getter takes an optional buildNets() result so getNetlist() computes the nets once.
    // Junctions only join nets here; they never reach C++.
    // ------------------------------------------------------------------
    /// Stable union-find key of a pin: gate id + "i"/"o" + side index.
    function pinKey(pin)
    {
        return pin.gate.gateId + (pin.isOutput ? "o" + (pin.pinIndex - pin.gate.inCount) : "i" + pin.pinIndex)
    }

    /// Union-find key of a wire end: pinKey() for a pin, "j" + id for a junction.
    function endKey(o)
    {
        return o.isJunction === true ? "j" + o.id : pinKey(o)
    }

    /**
     * @brief Works out the nets: which pins (and junctions) are wired together (union-find).
     *
     * Naming: a net driven by an INPUT is named after it ("A" -> "a"); every other net, including
     * unconnected pins, gets "n0", "n1", ... in part / pin order.
     *
     * @return <tt>{ all: [net names], of(end) -> name, root(end) -> key, pinCount(end) -> pins on the net }</tt>;
     *         @c end is a pin or a junction. Pass it to the get* functions to reuse it.
     */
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
            for (j = 0; j < gates[i].inCount + gates[i].outCount; ++j)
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
            for (j = 0; j < gates[i].inCount + gates[i].outCount; ++j)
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

    /// Net names (see buildNets()); pass a buildNets() result to avoid recomputing it.
    function getNets(nets)
    {
        return (nets || buildNets()).all
    }

    /// INPUT items: <tt>[{ name, net, value }]</tt>.
    function getInputs(nets)
    {
        nets = nets || buildNets()
        var out = []
        for (var i = 0; i < gates.length; ++i)
        {
            var g = gates[i]
            if (g.kind === "INPUT")
                out.push({ name: g.label, net: nets.of(g.pinRepeater.itemAt(0)), value: g.value })
        }
        return out
    }

    /**
     * @brief Every part except INPUT / OUTPUT: <tt>[{ type, inputs, outputs, params }]</tt>, pins as
     *        net names in the core's pin order. CUSTOM parts also carry <tt>pins: { portName: net }</tt>.
     */
    function getGates(nets)
    {
        nets = nets || buildNets()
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
            // pin order = partSpec() order = the core's pin order (Adder.h, Mux.h, FlipFlop.h, ...)
            var entry = { type: g.kind, inputs: ins, outputs: outs, params: g.spec.params }
            if (g.kind === "CUSTOM")
            {
                // custom parts bind their ports by NAME (see customlibrary.h)
                var pins = {}
                for (j = 0; j < g.inCount + g.outCount; ++j)
                    pins[g.pinRepeater.itemAt(j).pinLabel] = nets.of(g.pinRepeater.itemAt(j))
                entry.pins = pins
            }
            out.push(entry)
        }
        return out
    }

    /// OUTPUT items: <tt>[{ name, net }]</tt>.
    function getOutputs(nets)
    {
        nets = nets || buildNets()
        var out = []
        for (var i = 0; i < gates.length; ++i)
        {
            var g = gates[i]
            if (g.kind === "OUTPUT")
                out.push({ name: g.label, net: nets.of(g.pinRepeater.itemAt(0)) })
        }
        return out
    }

    /**
     * @brief C++ -> QML: shows simulation results on the OUTPUT items.
     * @param values <tt>{ "Y0": "1", "Y1": "0", "Y2": "?" ... }</tt>; any string is displayed, only "1" lights the lamp.
     */
    function setOutputs(values)
    {
        for (var i = 0; i < gates.length; ++i)
        {
            if (gates[i].kind === "OUTPUT" && gates[i].label in values)
                gates[i].level = String(values[gates[i].label])
        }
    }

    /**
     * @brief C++ -> QML: one call per simulator or preview update.
     * @param nets    <tt>{ netName: "0" / "1" / "X" / "Z" / "?" }</tt> (wire colours).
     * @param outputs <tt>{ "Y0": "1", ... }</tt> (OUTPUT lamps).
     * @param time    Simulation ticks (empty for the preview).
     * @param status  @c "running", @c "idle", @c "oscillation" or @c "preview".
     */
    function applySimState(nets, outputs, time, status)
    {
        netValues = nets
        setOutputs(outputs)
        simTime = String(time)
        simStatus = status
        wireLayer.requestPaint()
    }

    /**
     * @brief The whole canvas for C++, nets computed once.
     *
     * SandboxWindow::run_preview pulls this on every change and answers with
     * applySimState(..., "preview"); the submit button sends the same data with user_submit.
     * @return <tt>{ nets, gates, inputs, outputs }</tt> (see the get* functions).
     */
    function getNetlist()
    {
        var nets = buildNets()
        return { nets: getNets(nets), gates: getGates(nets), inputs: getInputs(nets), outputs: getOutputs(nets) }
    }

    /// Colour of a net (wire or junction) given one of its attached ends: red if it reaches fewer than two pins, else by value.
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

    // ------------------------------------------------------------------
    // Custom circuits: library, names, ports, editor Done / Cancel
    // ------------------------------------------------------------------

    /**
     * @brief C++ -> QML: the saved custom circuits.
     *
     * Placed custom parts keep their wires by port name; ends on ports that no longer exist come
     * loose (same rule as setParams()). Not an undo step: the change came from the editor.
     * @param lib <tt>{ name: { inputs: [ports], outputs: [ports], deps: [names] } }</tt>.
     * @param dir Folder of the circuit files (Custom section tooltip); optional.
     */
    function setCustomLibrary(lib, dir)
    {
        var recs = []
        var ends = ["a", "b"]
        for (var i = 0; i < wires.length; ++i)
            for (var k = 0; k < 2; ++k)
            {
                var o = wires[i][ends[k]]
                if (isPin(o) && o.gate.kind === "CUSTOM")
                    recs.push({ wire: wires[i], end: ends[k], gate: o.gate, label: o.pinLabel, x: o.cx, y: o.cy })
            }
        customLibrary = lib
        if (dir !== undefined)
            circuitsDir = dir
        for (var r = 0; r < recs.length; ++r)
        {
            var pin = pinByLabel(recs[r].gate, recs[r].label)
            if (pin)
                recs[r].wire[recs[r].end] = pin
            else
            {
                recs[r].wire[recs[r].end + "x"] = recs[r].x
                recs[r].wire[recs[r].end + "y"] = recs[r].y
                recs[r].wire[recs[r].end] = null
            }
        }
        commit(true)
    }

    /// C++ -> QML: short notice at the bottom of the canvas (a few seconds).
    function showMessage(text)
    {
        message = text
        messageTimer.restart()
    }

    /// Does custom circuit @p a contain @p b, directly or through other circuits?
    function circuitContains(a, b)
    {
        var todo = [a], seen = {}
        while (todo.length > 0)
        {
            var cur = todo.pop()
            if (seen[cur])
                continue
            seen[cur] = true
            var deps = customLibrary[cur] ? customLibrary[cur].deps : []
            for (var i = 0; i < deps.length; ++i)
            {
                if (deps[i] === b)
                    return true
                todo.push(deps[i])
            }
        }
        return false
    }

    /**
     * @brief Tiles of one palette section.
     * @param id @c "simple", @c "complex", @c "custom" or @c "io".
     * @return <tt>[{ kind, params, label }]</tt>. In the editor, Custom leaves out the circuit being
     *         edited and anything containing it (no loops).
     */
    function sectionTiles(id)
    {
        var kinds = id === "simple" ? simpleKinds : id === "complex" ? complexKinds
                  : id === "io" ? ["INPUT", "OUTPUT"] : []
        var out = []
        for (var i = 0; i < kinds.length; ++i)
            out.push({ kind: kinds[i], params: defaultParams(kinds[i]), label: kinds[i] })
        if (id === "custom")
        {
            var names = Object.keys(customLibrary).sort(function(p, q) { return p.toLowerCase() < q.toLowerCase() ? -1 : 1 })
            for (i = 0; i < names.length; ++i)
            {
                // the editor never offers the circuit being edited, or anything containing it (loops)
                if (editorMode && editName !== "" && (names[i] === editName || circuitContains(names[i], editName)))
                    continue
                out.push({ kind: "CUSTOM", params: { name: names[i] }, label: names[i] })
            }
        }
        return out
    }

    /// Placed copies of a custom circuit, including deleted ones undo could bring back.
    function placedCount(name)
    {
        var n = 0, all = gates.concat(graveyard)
        for (var i = 0; i < all.length; ++i)
            if (all[i].kind === "CUSTOM" && all[i].params.name === name)
                ++n
        return n
    }

    /**
     * @brief Custom tile menu -> Delete...: refuses while copies are placed, otherwise asks for
     *        confirmation and then emits @c delete_circuit (C++ also checks other circuits).
     */
    function requestDelete(name)
    {
        var n = placedCount(name)
        if (n > 0)
        {
            showMessage("Remove the " + n + " placed " + name + (n === 1 ? " part" : " parts") + " first (and clear undo with \"clear\" if needed).")
            return
        }
        confirm("Delete " + name + "?", "This deletes " + name + ".json from\n" + circuitsDir,
                function() { delete_circuit(name) })
    }

    readonly property var reservedNames: [
        "and", "nand", "or", "nor", "xor", "xnor", "not", "buf", "bufif0", "bufif1", "notif0", "notif1",
        "pullup", "pulldown", "adder", "mux", "shifter", "register", "dff", "tff", "jkff", "srff", "latch",
        "sll", "srl", "sra", "rol", "ror", "input", "output", "custom", "clock", "module"
    ]

    /**
     * @brief Checks a circuit name for the editor's live hint (C++ checks again on save).
     * @return An empty string if @p name is fine, else why not.
     */
    function nameProblem(name)
    {
        if (name === "")
            return "Give the circuit a name."
        if (!/^[A-Za-z][A-Za-z0-9_]{0,31}$/.test(name))
            return "Names start with a letter and use only letters, digits and _ (max 32)."
        if (reservedNames.indexOf(name.toLowerCase()) >= 0)
            return "\"" + name + "\" is a built-in part name."
        if (editName !== "" && name === editName)
            return ""
        var names = Object.keys(customLibrary)
        for (var i = 0; i < names.length; ++i)
            if (names[i].toLowerCase() === name.toLowerCase())
                return "A custom circuit called \"" + names[i] + "\" already exists."
        return ""
    }

    /**
     * @brief Checks a port name for INPUT / OUTPUT item @p g (editor).
     *
     * Must be a short identifier, must not look like an automatic net name ("n0"), and must be
     * unique ignoring case (INPUT nets are named after the lower-cased label).
     * @return An empty string if allowed, else why not.
     */
    function portNameProblem(name, g)
    {
        if (!/^[A-Za-z][A-Za-z0-9_]{0,15}$/.test(name))
            return "Port names start with a letter and use letters, digits and _ (max 16)."
        if (/^[nN][0-9]+$/.test(name))
            return "\"" + name + "\" looks like an internal net name (n0, n1, ...)."
        for (var i = 0; i < gates.length; ++i)
            if (gates[i] !== g && gates[i].isTerminal && gates[i].label.toLowerCase() === name.toLowerCase())
                return "Another port is already called \"" + gates[i].label + "\"."
        return ""
    }

    /// Renames an INPUT / OUTPUT port (one undo step), or shows why the name isn't allowed.
    function renamePort(g, name)
    {
        if (name === g.label)
            return
        var problem = portNameProblem(name, g)
        if (problem !== "")
        {
            showMessage(problem)
            return
        }
        var old = g.label
        g.label = name
        pushUndo(function() { g.label = old })
        commit(true)
    }

    /**
     * @brief Ports of the circuit being edited, in pin order: top to bottom, then left to right.
     * @param kind @c "INPUT" or @c "OUTPUT".
     * @return <tt>[{ name, net }]</tt>.
     */
    function portsOf(kind)
    {
        var nets = buildNets()
        var items = gates.filter(function(g) { return g.kind === kind })
        items.sort(function(p, q) { return p.y !== q.y ? p.y - q.y : p.x - q.x })
        return items.map(function(g) { return { name: g.label, net: nets.of(g.pinRepeater.itemAt(0)) } })
    }

    /**
     * @brief What still stops Done in the editor (name, at least one INPUT and OUTPUT, unique ports, pin limit).
     * @return An empty string when Done may be pressed, else the first problem.
     */
    function editorProblem(name)
    {
        var problem = nameProblem(name)
        if (problem !== "")
            return problem
        var ins = 0, outs = 0, seen = {}
        for (var i = 0; i < gates.length; ++i)
        {
            if (!gates[i].isTerminal)
                continue
            if (gates[i].kind === "INPUT") ++ins; else ++outs
            var key = gates[i].label.toLowerCase()
            if (seen[key])
                return "Two ports are called \"" + gates[i].label + "\"."
            seen[key] = true
        }
        if (ins === 0 || outs === 0)
            return "Add at least one INPUT and one OUTPUT (they become the part's pins)."
        if (ins + outs > maxPins)
            return "At most " + maxPins + " ports in total."
        return ""
    }

    /// Editor Done: emits @c editor_done (name, ports, netlist, layout) if editorProblem() allows it.
    function finishEditor(name)
    {
        if (editorProblem(name) !== "")
            return
        editor_done(name, portsOf("INPUT"), portsOf("OUTPUT"), getNetlist(), exportLayout())
    }

    /// Editor Cancel / window close: asks first if anything changed, then emits @c editor_cancel.
    function requestCancel()
    {
        if (undoDepth > 0)
            confirm("Discard this circuit?", "Your changes in the editor will be lost.", function() { editor_cancel() })
        else
            editor_cancel()
    }

    /**
     * @brief Yes / no dialog.
     * @param fn Runs on Yes.
     */
    function confirm(title, text, fn)
    {
        confirmDialog.title = title
        confirmDialog.text = text
        confirmDialog.yesAction = fn
        confirmDialog.open()
    }

    // the yes / no dialog from outside (tests, future keyboard handling)
    readonly property bool confirmOpen: confirmDialog.opened || confirmDialog.visible
    /// Answers the open yes / no dialog from code (tests, future keyboard handling).
    function answerConfirm(yes)
    {
        if (yes)
            confirmDialog.accept()
        else
            confirmDialog.reject()
    }

    // ------------------------------------------------------------------
    // Canvas <-> plain data (custom circuit files keep this to reopen them in the editor)
    //   { gates: [{ kind, params, x, y, label, value }], junctions: [{ id, x, y }],
    //     wires: [{ a, b }] }  with each end { gate: index, pin: label } | { junction: id } | { x, y }
    // ------------------------------------------------------------------
    /**
     * @brief The canvas as plain data (custom circuit files keep this to reopen them in the editor).
     * @return <tt>{ gates: [{ kind, params, x, y, label, value }], junctions: [{ id, x, y }], wires: [{ a, b }] }</tt>,
     *         each wire end being <tt>{ gate: index, pin: label }</tt>, <tt>{ junction: id }</tt> or <tt>{ x, y }</tt>.
     */
    function exportLayout()
    {
        function endRef(w, e)
        {
            var o = w[e]
            if (isPin(o))
                return { gate: gates.indexOf(o.gate), pin: o.pinLabel, x: o.cx, y: o.cy }
            if (isJunction(o))
                return { junction: o.id }
            return { x: w[e + "x"], y: w[e + "y"] }
        }
        var out = { gates: [], junctions: [], wires: [] }
        for (var i = 0; i < gates.length; ++i)
        {
            var g = gates[i]
            out.gates.push({ kind: g.kind, params: g.spec.params, x: g.x, y: g.y, label: g.label, value: g.value })
        }
        for (i = 0; i < junctions.length; ++i)
            out.junctions.push({ id: junctions[i].id, x: junctions[i].x, y: junctions[i].y })
        for (i = 0; i < wires.length; ++i)
            out.wires.push({ a: endRef(wires[i], "a"), b: endRef(wires[i], "b") })
        return out
    }

    /**
     * @brief Replaces the canvas with an exportLayout() result (C++ uses it to open a saved circuit).
     *        Pins are found by label; ends whose pin no longer exists become free ends. Starts with no undo history.
     */
    function importLayout(obj)
    {
        clearAll()
        if (!obj || !obj.gates)
            return
        var made = []
        for (var i = 0; i < obj.gates.length; ++i)
        {
            var e = obj.gates[i]
            var g = createPart(e.kind, e.params || ({}), world)
            g.x = e.x
            g.y = e.y
            g.z = 2
            g.gateId = nextGateId++
            g.label = e.label || ""
            g.value = !!e.value
            gates.push(g)
            made.push(g)
            if (g.kind === "INPUT") ++nextInputIndex
            else if (g.kind === "OUTPUT") ++nextOutputIndex
        }
        var byId = {}
        for (i = 0; i < (obj.junctions || []).length; ++i)
        {
            var j = { isJunction: true, id: nextJunctionId++, x: obj.junctions[i].x, y: obj.junctions[i].y }
            byId[obj.junctions[i].id] = j
            junctions.push(j)
        }
        function resolve(ref, w, e)
        {
            var target = null
            if (ref.gate !== undefined && ref.gate >= 0 && ref.gate < made.length)
                target = pinByLabel(made[ref.gate], ref.pin)
            else if (ref.junction !== undefined)
                target = byId[ref.junction] || null
            w[e] = target
            w[e + "x"] = ref.x !== undefined ? ref.x : 0     // free end, or where a missing pin was
            w[e + "y"] = ref.y !== undefined ? ref.y : 0
        }
        for (i = 0; i < (obj.wires || []).length; ++i)
        {
            var w = {}
            resolve(obj.wires[i].a, w, "a")
            resolve(obj.wires[i].b, w, "b")
            wires.push(w)
        }
        commit(true)
    }

    /**
     * @brief Creates a part item (palette icon, drag ghost, loaded layout, tests); it is not placed
     *        until dropGate().
     * @param kind       Part kind ("AND", "ADDER", "CUSTOM", ...).
     * @param params     Settings; default: defaultParams(kind).
     * @param parentItem Visual parent.
     * @param extra      More initial properties (preview, z, scale, ...); optional.
     */
    function createPart(kind, params, parentItem, extra)
    {
        var props = { kind: kind, params: params || defaultParams(kind) }
        for (var key in extra || {})
            props[key] = extra[key]
        return gateComp.createObject(parentItem, props)
    }

    /// Settings box: changes one setting of @p part (one undo step through setParams()).
    function changeParam(part, key, value)
    {
        if (!part || part.spec.params[key] === value)
            return
        var np = Object.assign({}, part.spec.params)
        np[key] = value
        setParams(part, np)
    }

    /// Toolbar buttons (top right of the canvas), by their label.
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
    // One component for every placeable item (Part.qml; see partSpec for the catalogue).
    // createPart() is the only place that instantiates it.
    // ------------------------------------------------------------------
    Component
    {
        id: gateComp
        Part { sandbox: window }
    }

    // sidebar (GatePalette.qml) | canvas
    RowLayout
    {
        anchors.fill: parent
        spacing: 0

        //drag source for gate types
        GatePalette { sandbox: window }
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
                            Geometry.strokeRoute(ctx, window.routeOf(w))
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
                        Geometry.strokeRoute(ctx, pts)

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

            // settings box (top left): shown for a selected part that has settings
            SettingsBox { sandbox: window }

            // editor: what Done still needs
            Text
            {
                visible: window.editorMode && window.editorHint !== ""
                anchors.top: parent.top
                anchors.right: parent.right
                anchors.topMargin: 46
                anchors.rightMargin: 18
                z: 5
                text: window.editorHint
                color: "#f85149"
                font.pixelSize: 12
            }

            // timed notice (showMessage)
            Rectangle
            {
                visible: window.message !== ""
                anchors.horizontalCenter: parent.horizontalCenter
                anchors.bottom: parent.bottom
                anchors.bottomMargin: 66
                z: 7
                width: Math.min(parent.width - 40, messageText.implicitWidth + 24)
                height: messageText.implicitHeight + 14
                radius: 4
                color: "#2b2f38"
                border.color: "#58a6ff"
                Text
                {
                    id: messageText
                    objectName: "messageText"
                    anchors.centerIn: parent
                    width: parent.width - 24
                    horizontalAlignment: Text.AlignHCenter
                    wrapMode: Text.WordWrap
                    text: window.message
                    color: "white"
                }
                Timer { id: messageTimer; interval: 4500; onTriggered: window.message = "" }
            }

            Dialog
            {
                id: confirmDialog
                property var yesAction: null
                property alias text: confirmText.text
                parent: Overlay.overlay
                anchors.centerIn: parent
                modal: true
                width: 400
                standardButtons: Dialog.Yes | Dialog.No
                Label { id: confirmText; width: confirmDialog.availableWidth; wrapMode: Text.WordWrap }
                onAccepted: if (yesAction) yesAction()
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
            ZoomBar { sandbox: window }

            // toolbar: evaluation mode (instant / step), next (step mode only), custom circuit, undo;
            // in the editor: circuit name, Done, Cancel, undo
            SandboxToolbar { sandbox: window }
        }
    }
    onZoomChanged: repaintAll()
    minimumWidth: window.Layout.minimumWidth
    minimumHeight: window.Layout.minimumHeight
}
