import QtQuick
import QtTest
import "Helpers.js" as H

// Wires, routing, junctions, delete / undo, selection.
SandboxTestCase {
    name: "Wiring"

    // A, B -> AND -> Y0, plus a spare Y1. Returns the parts and wires.
    function andCircuit() {
        var c = {}
        c.A = H.place(sb, "INPUT", 20, 100)
        c.B = H.place(sb, "INPUT", 20, 300)
        c.and = H.place(sb, "AND", 300, 200)
        c.y0 = H.place(sb, "OUTPUT", 600, 200)
        c.y1 = H.place(sb, "OUTPUT", 600, 400)
        c.wA = H.wireFrom(sb, H.pin(c.A, 0), H.pin(c.and, 0))
        c.wB = H.wireFrom(sb, H.pin(c.B, 0), H.pin(c.and, 1))
        c.wOut = H.wireFrom(sb, H.pin(c.and, 2), H.pin(c.y0, 0))
        return c
    }

    // a point on the AND -> Y0 wire, away from both pins
    function outWirePoint(c) {
        var r = sb.routeOf(c.wOut)
        return r.length > 3 ? { x: r[2].x, y: (r[2].y + r[3].y) / 2 }
                            : { x: (r[1].x + r[2].x) / 2, y: (r[1].y + r[2].y) / 2 }
    }

    function test_placeSnapAndSelect() {
        var c = andCircuit()
        compare(c.and.x % 10, 0, "grid snap x")
        compare(c.and.y % 10, 0, "grid snap y")
        var last = H.place(sb, "OR", 300, 500)
        verify(sb.selected && sb.selected.ref === last, "a new part is selected")
    }

    function test_netlistAndPins() {
        var c = andCircuit()
        compare(JSON.stringify(sb.getNetlist().gates),
                '[{"type":"AND","inputs":["a","b"],"outputs":["n0"],"params":{}}]')
        verify(H.pin(c.and, 0).connected && H.pin(c.y0, 0).connected, "pins connected")
    }

    function test_routeIsOrthogonal() {
        var c = andCircuit()
        var r = sb.routeOf(c.wA)
        verify(r.length >= 3, "has corners")
        for (var k = 1; k < r.length; ++k)
            verify(r[k].x === r[k - 1].x || r[k].y === r[k - 1].y, "segment " + k + " is horizontal or vertical")
    }

    function test_branchJunctionAndUndo() {
        var c = andCircuit()
        var mid = outWirePoint(c)
        var nw = sb.wires.length, depth = sb.undoDepth
        sb.pressCanvas(mid.x, mid.y, false)
        verify(sb.pressHit !== null, "press on wire body hits it")
        sb.dragCanvas(mid.x + 10, mid.y + 10)
        verify(sb.junctions.length === 1 && sb.activeWire, "split started")
        sb.dragCanvas(H.pin(c.y1, 0).cx, H.pin(c.y1, 0).cy)
        sb.releaseCanvas(H.pin(c.y1, 0).cx, H.pin(c.y1, 0).cy)
        compare(sb.wires.length, nw + 2, "split = 2 more wires")
        compare(sb.undoDepth, depth + 1, "one undo step")
        var nl = sb.getNetlist()
        verify(nl.outputs[0].net === "n0" && nl.outputs[1].net === "n0", "both outputs on the AND net")
        verify(H.pin(c.y1, 0).connected, "branch pin connected")

        sb.pressCanvas(mid.x, mid.y, false)
        sb.releaseCanvas(mid.x, mid.y)
        compare(sb.selected.kind, "junction", "click on the junction selects it")

        sb.undo()
        verify(sb.junctions.length === 0 && sb.wires.length === nw && sb.wires.indexOf(c.wOut) >= 0, "undo restores the wire")
        verify(sb.getNetlist().outputs[1].net !== "n0", "Y1 detached after undo")
    }

    function test_deleteJunction() {
        var c = andCircuit()
        var mid = outWirePoint(c)
        H.branch(sb, mid, H.pin(c.y1, 0))
        var j = sb.junctions[0], nw = sb.wires.length
        sb.deleteJunction(j)
        verify(sb.junctions.length === 0 && sb.wires.length === nw - 3, "3-way junction delete removes its wires")
        sb.undo()
        verify(sb.junctions.length === 1 && sb.wires.length === nw, "undo junction delete")

        // delete the branch, then the 2-wire junction merges back into one wire
        sb.deleteWires(sb.wiresAt(j).filter(function(w) { return w.b === H.pin(c.y1, 0) || w.a === H.pin(c.y1, 0) }))
        sb.deleteJunction(j)
        verify(sb.junctions.length === 0 && sb.getNetlist().outputs[0].net === "n0", "2-way junction merges back")
    }

    function test_noJunctionOnPin() {
        var c = andCircuit()
        var p0 = H.pin(c.y0, 0)
        sb.pressCanvas(p0.cx - 10, p0.cy, false)
        verify(sb.pressHit !== null, "hit the wire near the pin")
        sb.dragCanvas(p0.cx - 10, p0.cy + 30)
        sb.releaseCanvas(p0.cx - 10, p0.cy + 30)
        compare(sb.junctions.length, 0, "no junction within the pin radius")
    }

    function test_deleteGateKeepsWires() {
        var c = andCircuit()
        var nw = sb.wires.length
        sb.deleteGate(c.and)
        verify(sb.gates.indexOf(c.and) < 0 && !c.and.visible && sb.wires.length === nw, "gate soft-deleted, wires kept")
        compare(c.wA.b, null, "wire end dangling")
        compare(sb.getNetlist().gates.length, 0, "AND gone from the netlist")
        sb.undo()
        verify(sb.gates.indexOf(c.and) >= 0 && c.and.visible && c.wA.b === H.pin(c.and, 0), "undo reattaches")

        nw = sb.wires.length
        sb.deletePinWires(H.pin(c.and, 1))
        compare(sb.wires.length, nw - 1, "right-click pin deletes its wires")
        sb.undo()
    }

    function test_selectionAndToggle() {
        var c = andCircuit()
        sb.select("wire", c.wA)
        sb.deleteSelected()
        verify(sb.wires.indexOf(c.wA) < 0 && sb.selected === null, "Delete removes the selected wire, selection cleared")
        sb.undo()
        sb.select("gate", c.and)
        sb.pressCanvas(700, 650, false)
        sb.releaseCanvas(700, 650)
        compare(sb.selected, null, "click on empty canvas deselects")
        sb.toggleInput(c.A)
        verify(c.A.value, "toggle")
        sb.undo()
        verify(!c.A.value, "undo toggle")
    }

    function test_feedbackRouteAvoidsBox() {
        var d = H.place(sb, "DFF", 400, 500)
        var fw = H.wireFrom(sb, H.pin(d, 3), H.pin(d, 0))      // Q-bar -> D
        var fr = sb.routeOf(fw)
        for (var k = 1; k < fr.length; ++k)
            for (var t = 0.05; t < 1; t += 0.05) {
                var x = fr[k - 1].x + (fr[k].x - fr[k - 1].x) * t, y = fr[k - 1].y + (fr[k].y - fr[k - 1].y) * t
                verify(!(x > d.x + 1 && x < d.x + d.width - 1 && y > d.y + 1 && y < d.y + d.height - 1),
                       "route point " + x + "," + y + " is outside the DFF box")
            }
        verify(JSON.stringify(sb.getGates()).indexOf('"DFF"') >= 0, "DFF in the netlist")
    }

    // X -> Y0 with a junction branching to Y1; then both leaving wires are deleted
    function test_deadEndJunctionDissolves() {
        var X = H.place(sb, "INPUT", 20, 100), I1 = H.place(sb, "OUTPUT", 500, 100)
        var I2 = H.place(sb, "OUTPUT", 500, 300), I3 = H.place(sb, "OUTPUT", 500, 500)
        var wm = H.wireFrom(sb, H.pin(X, 0), H.pin(I1, 0))
        H.branch(sb, H.midOfSegment(sb.routeOf(wm), 100, false), H.pin(I2, 0))
        var J = sb.junctions[0]
        compare(sb.wiresAt(J).length, 3, "junction with 3 wires")
        var leaving = sb.wiresAt(J).filter(function(w) { var o = w.a === J ? w.b : w.a; return o === H.pin(I1, 0) || o === H.pin(I2, 0) })
        var depthBefore = sb.undoDepth
        sb.deleteWires([leaving[0]])
        sb.deleteWires([leaving[1]])
        var rest = sb.wires.filter(function(w) { return w.a === H.pin(X, 0) || w.b === H.pin(X, 0) })
        verify(sb.junctions.length === 0 && rest.length === 1, "a junction left with 1 wire dissolves")
        var fe = rest[0].a === null ? "a" : "b"
        verify(rest[0][fe] === null && rest[0][fe + "x"] === J.x && rest[0][fe + "y"] === J.y, "free end where the junction was")

        sb.pressCanvas(J.x, J.y, false)
        sb.dragWire(J.x + 20, J.y + 20)
        compare(sb.activeWire, rest[0], "free end picked up")
        sb.dragWire(H.pin(I3, 0).cx, H.pin(I3, 0).cy)
        compare(sb.snapPin, H.pin(I3, 0), "snap ring on the target pin")
        sb.finishWire(H.pin(I3, 0).cx, H.pin(I3, 0).cy)
        verify(sb.snapPin === null && sb.getNetlist().outputs[2].net === "a", "dead end now connects")
        sb.undo(); sb.undo()
        verify(sb.junctions.length === 1 && sb.wiresAt(sb.junctions[0]).length === 2, "undo restores one branch + junction")
        sb.undo()
        verify(sb.wiresAt(J).length === 3 && sb.undoDepth === depthBefore, "undo restores all")
    }

    function test_junctionDropTargets() {
        var X = H.place(sb, "INPUT", 20, 100), I1 = H.place(sb, "OUTPUT", 500, 100)
        var I2 = H.place(sb, "OUTPUT", 500, 300), I3 = H.place(sb, "OUTPUT", 500, 500)
        var wm = H.wireFrom(sb, H.pin(X, 0), H.pin(I1, 0))
        H.branch(sb, H.midOfSegment(sb.routeOf(wm), 100, false), H.pin(I2, 0))
        var J = sb.junctions[0]

        // drop the 3-wire junction on a free input pin: all its wires join that pin
        var I4 = H.place(sb, "OUTPUT", 300, 600), t4 = H.pin(I4, 0)
        sb.pressCanvas(J.x, J.y, false)
        sb.dragCanvas(t4.cx, t4.cy)
        compare(sb.snapPin, t4, "snap ring while dragging the junction")
        sb.releaseCanvas(t4.cx, t4.cy)
        verify(sb.junctions.length === 0 && sb.wiresAt(t4).length === 3, "junction dropped on a pin joins all wires")
        verify(sb.getNetlist().outputs.every(function(o) { return o.net === "a" || o.name === "Y2" }), "everything on net a")
        sb.undo()
        verify(sb.junctions.length === 1 && sb.wiresAt(J).length === 3 && J.x !== t4.cx, "undo the drop")

        // drop it back on its own source pin: the loop wire is removed
        var nw = sb.wires.length, src = H.pin(X, 0)
        sb.pressCanvas(J.x, J.y, false)
        sb.dragCanvas(src.cx, src.cy)
        sb.releaseCanvas(src.cx, src.cy)
        verify(sb.junctions.length === 0 && sb.wires.length === nw - 1 && sb.wiresAt(src).length === 2, "loop wire removed")
        sb.undo()
        verify(sb.wires.length === nw && sb.junctions.length === 1, "undo the loop removal")

        // junction onto another junction: they merge
        var wb = sb.wiresAt(J).filter(function(w) { var o = w.a === J ? w.b : w.a; return o === H.pin(I2, 0) })[0]
        H.branch(sb, H.midOfSegment(sb.routeOf(wb), 60, true), H.pin(I3, 0))
        compare(sb.junctions.length, 2, "second junction")
        var J2 = sb.junctions[1]
        sb.pressCanvas(J2.x, J2.y, false)
        sb.dragCanvas(J.x, J.y)
        sb.releaseCanvas(J.x, J.y)
        compare(sb.junctions.length, 1, "junctions merged")
        verify(sb.getNetlist().outputs.every(function(o) { return o.net === "a" || o.name === "Y3" }), "still one net")
    }
}
