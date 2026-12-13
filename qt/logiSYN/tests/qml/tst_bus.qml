import QtQuick
import QtTest
import "Helpers.js" as H

// Multi-bit wires (buses): bit-level netlist, splitters, bus INPUT / OUTPUT, width rules.
SandboxTestCase {
    name: "Bus"
    when: windowShown

    SignalSpy { id: spy }

    // 4-bit INPUT A (value 5 = 0101) -> SPLIT 4 -> D0, D2 -> AND -> Y0
    function splitCircuit() {
        var c = {}
        c.a = H.place(sb, "INPUT", 40, 100, { bits: 4 })
        sb.setInputValue(c.a, 5)
        c.sp = H.place(sb, "SPLITTER", 220, 80, { bits: 4 })
        c.and = H.place(sb, "AND", 420, 100)
        c.y = H.place(sb, "OUTPUT", 620, 100)
        c.bus = H.wireFrom(sb, H.pin(c.a, 0), sb.pinByLabel(c.sp, "D"))
        H.wireFrom(sb, sb.pinByLabel(c.sp, "D0"), H.pin(c.and, 0))
        H.wireFrom(sb, sb.pinByLabel(c.sp, "D2"), H.pin(c.and, 1))
        H.wireFrom(sb, H.pin(c.and, 2), H.pin(c.y, 0))
        return c
    }

    function test_splitterNetlist() {
        var c = splitCircuit()
        compare(c.bus.b, sb.pinByLabel(c.sp, "D"), "4-bit wire joins the 4-bit splitter pin")
        compare(sb.pinByLabel(c.sp, "D").bits, 4)
        var nl = sb.getNetlist()
        verify(["a[0]", "a[1]", "a[2]", "a[3]"].every(function(n) { return nl.nets.indexOf(n) >= 0 }), "bus nets per bit: " + nl.nets)
        compare(nl.gates.length, 1, "the splitter is not a simulator part")
        compare(JSON.stringify(nl.gates[0].inputs), '["a[0]","a[2]"]', "AND reads bits 0 and 2 of the bus")
        compare(JSON.stringify(nl.inputs.map(function(i) { return [i.name, i.net, i.value] })),
                '[["A[0]","a[0]",true],["A[1]","a[1]",false],["A[2]","a[2]",true],["A[3]","a[3]",false]]',
                "a bus INPUT is one input per bit")
    }

    function test_joinIntoBusOutput() {
        var b = H.place(sb, "INPUT", 40, 100), cc = H.place(sb, "INPUT", 40, 220)
        var sp = H.place(sb, "SPLITTER", 300, 120, { bits: 2 })
        var y = H.place(sb, "OUTPUT", 560, 120, { bits: 2 })
        H.wireFrom(sb, H.pin(b, 0), sb.pinByLabel(sp, "D0"))
        H.wireFrom(sb, H.pin(cc, 0), sb.pinByLabel(sp, "D1"))
        H.wireFrom(sb, sb.pinByLabel(sp, "D"), H.pin(y, 0))
        compare(b.label + cc.label, "AB")
        compare(JSON.stringify(sb.getOutputs()), '[{"name":"Y0[0]","net":"a"},{"name":"Y0[1]","net":"b"}]',
                "the same splitter joins bits into a bus")
        sb.setOutputs({ "Y0[0]": "1", "Y0[1]": "0" })
        compare(y.level, "01", "bus OUTPUT keeps its bits, most significant first")
        compare(y.caption, "Y0 = 1", "and shows the decimal value")
        sb.setOutputs({ "Y0[0]": "1", "Y0[1]": "X" })
        compare(y.caption, "Y0 = ?", "unknown bits -> ?")
    }

    // MERGER: the splitter's mirror image (bits in on the left, bus out on the right)
    function test_mergerJoinsBits() {
        var a = H.place(sb, "INPUT", 40, 100), b = H.place(sb, "INPUT", 40, 220)
        var mg = H.place(sb, "MERGER", 300, 120, { bits: 2 })
        var y = H.place(sb, "OUTPUT", 560, 120, { bits: 2 })
        verify(!sb.pinByLabel(mg, "D0").isOutput && sb.pinByLabel(mg, "D").isOutput, "bits are inputs, the bus is the output")
        compare(sb.pinByLabel(mg, "D").bits, 2)
        H.wireFrom(sb, H.pin(a, 0), sb.pinByLabel(mg, "D0"))
        H.wireFrom(sb, H.pin(b, 0), sb.pinByLabel(mg, "D1"))
        var bus = H.wireFrom(sb, sb.pinByLabel(mg, "D"), H.pin(y, 0))
        compare(bus.b, H.pin(y, 0), "2-bit bus joins the 2-bit OUTPUT")
        compare(JSON.stringify(sb.getOutputs()), '[{"name":"Y0[0]","net":"a"},{"name":"Y0[1]","net":"b"}]', "D0 is the least significant bit")
        compare(sb.getGates().length, 0, "not a simulator part")
        sb.setInputValue(a, 1)
        sb.setOutputs({ "Y0[0]": "1", "Y0[1]": "0" })
        compare(y.caption, "Y0 = 1")
    }

    // a bus split into bits and merged back is the same bus
    function test_splitThenMerge() {
        var a = H.place(sb, "INPUT", 40, 100, { bits: 4 })
        var sp = H.place(sb, "SPLITTER", 200, 80, { bits: 4 })
        var mg = H.place(sb, "MERGER", 420, 80, { bits: 4 })
        var y = H.place(sb, "OUTPUT", 640, 100, { bits: 4 })
        H.wireFrom(sb, H.pin(a, 0), sb.pinByLabel(sp, "D"))
        for (var k = 0; k < 4; ++k)
            H.wireFrom(sb, sb.pinByLabel(sp, "D" + k), sb.pinByLabel(mg, "D" + (3 - k)))     // reversed
        H.wireFrom(sb, sb.pinByLabel(mg, "D"), H.pin(y, 0))
        compare(JSON.stringify(sb.getOutputs().map(function(o) { return o.net })), '["a[3]","a[2]","a[1]","a[0]"]',
                "bit order reversed through the wiring")
    }

    function test_busInputValue() {
        var a = H.place(sb, "INPUT", 40, 100, { bits: 4 })
        spy.clear(); spy.target = sb; spy.signalName = "input_toggled"
        sb.setInputValue(a, 11)                     // 1011: bits 0, 1, 3 change
        compare(a.value, 11)
        compare(a.caption, "A = 11")
        compare(spy.count, 3, "one input_toggled per changed bit")
        compare(JSON.stringify(spy.signalArguments.map(function(x) { return x[0] + "=" + x[1] })), '["A[0]=true","A[1]=true","A[3]=true"]')
        sb.undo()
        compare(a.value, 0, "undo")
        sb.setInputValue(a, 99)
        compare(a.value, 15, "clamped to 4 bits")
        compare(sb.decimalOf("1011"), "11")
        compare(sb.decimalOf("1?11"), "?")
    }

    // an INPUT is a panel of switches, one per bit (columns of 8, bit 0 at the top left):
    // double-clicking a switch flips that bit
    function test_inputSwitches() {
        var a = H.place(sb, "INPUT", 40, 100, { bits: 12 })
        var s = a.spec.cells
        compare(s.length, 12, "one switch per bit")
        verify(s[1].x === s[0].x && s[1].y > s[0].y, "bit 1 under bit 0")
        verify(s[8].x > s[7].x && s[8].y === s[0].y, "bit 8 starts the next column")
        spy.clear(); spy.target = sb; spy.signalName = "input_toggled"
        mouseDoubleClickSequence(a, s[9].x, s[9].y)
        compare(a.value, 512, "switch 9 flips bit 9")
        compare(JSON.stringify(spy.signalArguments.map(function(x) { return x[0] + "=" + x[1] })), '["A[9]=true"]',
                "C++ hears the one bit")
        mouseDoubleClickSequence(a, s[0].x, s[0].y)
        compare(a.value, 513)
        mouseDoubleClickSequence(a, s[9].x, s[9].y)
        compare(a.value, 1, "and back")
        mouseDoubleClickSequence(a, a.width / 2, 8)
        compare(a.value, 1, "the caption isn't a switch")
        sb.undo()
        compare(a.value, 513, "each flip is one undo step")

        // a 1-bit INPUT flips wherever it is double-clicked, as before
        var b = H.place(sb, "INPUT", 300, 100)
        mouseDoubleClickSequence(b, b.width / 2, 8)
        compare(b.value, 1)
        mouseDoubleClickSequence(b, b.spec.cells[0].x, b.spec.cells[0].y)
        compare(b.value, 0)
    }

    // an OUTPUT is a panel of lamps, one per bit, laid out like the INPUT's switches:
    // 1 lights a lamp, 0 leaves it dark, an unknown bit glows dimly
    function test_outputLamps() {
        var y = H.place(sb, "OUTPUT", 40, 100, { bits: 4 }), z = H.place(sb, "OUTPUT", 300, 100)
        function lamps(o) {
            var out = []
            for (var k = 0; k < o.bits; ++k)
                out.push(findChild(o, "lamp" + k).lit)
            return out.join(",")
        }
        compare(lamps(y), "dim,dim,dim,dim", "not simulated yet: unknown")
        compare(lamps(z), "dim")
        verify(y.spec.cells[1].y > y.spec.cells[0].y, "bit 1 under bit 0")
        sb.applySimState({}, { "Y0[0]": "1", "Y0[1]": "0", "Y0[2]": "X", "Y0[3]": "1", Y1: "1" }, "", "idle")
        compare(lamps(y), "on,off,dim,on", "bit 0 at the top")
        compare(lamps(z), "on")
        sb.applySimState({}, { Y1: "0" }, "", "idle")
        compare(lamps(z), "off")
        sb.applySimState({}, { Y1: "Z" }, "", "idle")
        compare(lamps(z), "dim")
    }

    function test_widthMismatchRefused() {
        var a = H.place(sb, "INPUT", 40, 100, { bits: 4 }), and = H.place(sb, "AND", 400, 100)
        var t = H.pin(and, 0)
        sb.pressPin(H.pin(a, 0), H.pin(a, 0).cx, H.pin(a, 0).cy, true)
        sb.dragWire(t.cx, t.cy)
        verify(sb.snapPin === t && !sb.snapOk, "the snap ring warns before the drop")
        sb.message = ""
        sb.finishWire(t.cx, t.cy)
        var w = sb.wires[sb.wires.length - 1]
        verify(w.b === null, "4-bit wire not connected to a 1-bit pin")
        verify(sb.message.indexOf("can't connect") > 0, sb.message)

        // a branch from a 4-bit bus junction onto a 1-bit pin is refused too
        var sp = H.place(sb, "SPLITTER", 220, 300, { bits: 4 })
        var bus = H.wireFrom(sb, H.pin(a, 0), sb.pinByLabel(sp, "D"))
        var at = H.midOfSegment(sb.routeOf(bus), 30, true) || H.midOfSegment(sb.routeOf(bus), 30, false)
        H.branch(sb, at, H.pin(and, 1))
        var branch = sb.wires[sb.wires.length - 1]
        verify(sb.junctions.length === 1 && branch.b === null, "branch end stays loose")
        compare(sb.endBits(sb.junctions[0]), 4, "the junction is part of the 4-bit bus")
    }

    function test_widthChangeLoosensEnds() {
        var a = H.place(sb, "INPUT", 40, 100), and = H.place(sb, "AND", 400, 100)
        var w = H.wireFrom(sb, H.pin(a, 0), H.pin(and, 0))
        sb.setInputValue(a, 1)
        sb.setParams(a, { bits: 4 })
        verify(w.a === null, "1-bit wire comes loose when the INPUT becomes 4 bits wide")
        sb.undo()
        verify(w.a === H.pin(a, 0) && a.spec.params.bits === 1 && a.value === 1, "undo reattaches it")

        sb.setParams(a, { bits: 4 })
        sb.setInputValue(a, 13)
        sb.setParams(a, { bits: 2 })
        compare(a.value, 1, "narrower INPUT keeps the low bits (13 = 1101 -> 01)")
        sb.undo()
        verify(a.value === 13 && a.spec.params.bits === 4, "undo restores width and value")
    }

    function test_busHoverValue() {
        var c = splitCircuit()
        sb.applySimState({ "a[0]": "1", "a[1]": "0", "a[2]": "1", "a[3]": "0" }, {}, "", "preview")
        var info = sb.hoverInfo({ kind: "wire", ref: c.bus })
        compare(info.title, "Net a")
        compare(info.lines[0], "Width: 4 bits")
        compare(info.lines[1], "Value: 0b0101 = 5 (0x5)  (preview)")
        var sp = sb.hoverInfo({ kind: "part", ref: c.sp })
        verify(sp.lines.some(function(l) { return l.indexOf("D=0b0101 = 5") >= 0 }), JSON.stringify(sp.lines))
    }

    function test_wireStyles() {
        compare([1, 2, 4, 5, 8, 9, 16, 17, 32].map(sb.busTier).join(","), "0,1,1,2,2,3,3,4,4", "width tiers")
        verify(sb.wireThickness(1) < sb.wireThickness(4) && sb.wireThickness(4) < sb.wireThickness(8)
               && sb.wireThickness(8) < sb.wireThickness(16) && sb.wireThickness(16) < sb.wireThickness(32), "thicker per tier")
        var colors = [2, 5, 9, 17].map(function(b) { return String(sb.busColor(b)) })
        compare(colors.filter(function(c, i) { return colors.indexOf(c) === i }).length, 4, "one color per tier")

        var c = splitCircuit()
        var n = sb.nets()
        var bus = sb.wireStyle(n, c.bus.a, true)
        verify(bus.bits === 4 && !bus.dashed && Qt.colorEqual(bus.color, sb.busColor(4)), "connected bus: tier color, solid")
        var loose = H.wireFrom(sb, { x: 600, y: 500 }, { x: 680, y: 560 })
        var ls = sb.wireStyle(sb.nets(), null, false)
        verify(ls.dashed && Qt.colorEqual(ls.color, sb.dull(sb.wireConnected)), "loose 1-bit wire: dull white, dashed")
        var half = sb.wireStyle(sb.nets(), H.pin(c.y, 0), false)
        verify(half.dashed && !Qt.colorEqual(half.color, "red"), "no red anywhere")
        var outNet = {}
        outNet[sb.nets().of(H.pin(c.and, 2))] = "1"
        sb.applySimState(outNet, {}, "", "preview")
        var andOut = sb.wireStyle(sb.nets(), H.pin(c.and, 2), true)
        compare(String(andOut.color), String(sb.wireOn), "1-bit wires still show their value")

        var dpin = sb.pinByLabel(c.sp, "D")
        verify(dpin.metal && Qt.colorEqual(dpin.border.color, sb.busColor(4)),
               "bus pin: a metal ball with a ring of its tier color")
        compare(dpin.width, H.pin(c.and, 0).width, "same size as other pins")
    }

    function test_midpoint() {
        var m = sb.midOfRouteForTest([{ x: 0, y: 0 }, { x: 100, y: 0 }, { x: 100, y: 100 }])
        verify(m.x === 100 && m.y === 0, "halfway along the route's length: " + JSON.stringify(m))
        m = sb.midOfRouteForTest([{ x: 0, y: 0 }, { x: 40, y: 0 }])
        verify(m.x === 20 && m.horizontal, JSON.stringify(m))
    }

    function test_layoutRoundTripKeepsWidths() {
        var c = splitCircuit()
        var before = JSON.stringify(sb.getNetlist())
        sb.importLayout(JSON.parse(JSON.stringify(sb.exportLayout())))
        compare(JSON.stringify(sb.getNetlist()), before, "bus widths, values and splitters survive save / load")
    }
}
