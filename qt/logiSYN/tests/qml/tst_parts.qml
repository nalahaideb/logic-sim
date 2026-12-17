import QtQuick
import QtTest
import "Helpers.js" as H

// Part catalog (partSpec), settings changes and the settings box.
SandboxTestCase {
    name: "Parts"

    function test_everyKindPlaces() {
        var kinds = sb.simpleKinds.concat(sb.complexKinds)
        for (var i = 0; i < kinds.length; ++i) {
            var g = H.place(sb, kinds[i], 20 + (i % 5) * 150, 20 + Math.floor(i / 5) * 170)
            var spec = sb.partSpec(kinds[i], g.params)
            verify(sb.gates.indexOf(g) >= 0, kinds[i] + " placed")
            compare(g.inCount, spec.ins.length, kinds[i] + " inputs")
            compare(g.outCount, spec.outs.length, kinds[i] + " outputs")
            var active = 0
            for (var p = 0; p < g.pinRepeater.count; ++p)
                if (H.pin(g, p).active)
                    ++active
            compare(active, spec.ins.length + spec.outs.length, kinds[i] + " active pins")
        }
        compare(sb.getGates().length, kinds.length - 2, "getGates has every part except the splitter and merger (not simulator parts)")
    }

    // the 8-segment display: one 8-bit pin, least significant first: bit 0 = A ... bit 6 = G, bit 7 = DP
    function test_display() {
        verify(sb.sectionTiles("complex").some(function(t) { return t.kind === "DISPLAY" }), "in the complex section")
        var b = H.place(sb, "INPUT", 40, 100, { bits: 8 }), d = H.place(sb, "DISPLAY", 400, 100)
        compare(d.spec.inWidths[0], 8)
        H.wireFrom(sb, H.pin(b, 0), H.pin(d, 0))
        var e = sb.getGates().filter(function(g) { return g.type === "DISPLAY" })[0]
        verify(e.inputs.length === 8 && e.outputs.length === 0, "8 bit nets in, nothing out")
        var vals = {}
        for (var k = 0; k < 8; ++k)
            vals["a[" + k + "]"] = (k === 1 || k === 2 || k === 7) ? "1" : "0"     // "1." : B, C and DP
        vals["a[3]"] = "?"
        sb.applySimState(vals, {}, "", "preview")
        var sym = findChild(d, "digitSymbol")
        verify(sym !== null)
        compare(JSON.stringify(sym.values), '["0","1","1","?","0","0","0","1"]')
        verify(Qt.colorEqual(sym.colorOf(1), sym.colorOf(7)) && !Qt.colorEqual(sym.colorOf(0), sym.colorOf(1)), "lit / dark")
        verify(!Qt.colorEqual(sym.colorOf(3), sym.colorOf(0)) && !Qt.colorEqual(sym.colorOf(3), sym.colorOf(1)),
               "unknown: a color of its own")
    }

    function test_netlistEntries() {
        H.place(sb, "ADDER", 100, 100)
        H.place(sb, "MUX", 400, 100)
        var gg = sb.getGates()
        var add = gg.filter(function(e) { return e.type === "ADDER" })[0]
        verify(add.params.size === 1 && add.inputs.length === 3 && add.outputs.length === 2, "adder carries params + pins")
        var mux = gg.filter(function(e) { return e.type === "MUX" })[0]
        verify(mux.inputs.length === 3 && mux.params.width === 2, "mux 2:1 = D0 D1 S0")
    }

    function test_pinOrderMatchesCore() {
        compare(JSON.stringify(sb.partSpec("REGISTER", { size: 4 }).ins), '["D0","D1","D2","D3","CLK","EN","RESET","OE"]')
        compare(JSON.stringify(sb.partSpec("MUX", { width: 4, bits: 2 }).ins),
                '["D0.0","D0.1","D1.0","D1.1","D2.0","D2.1","D3.0","D3.1","S0","S1"]')
        compare(JSON.stringify(sb.partSpec("JKFF", { setReset: true }).ins), '["J","K","CLK","SET","RESET"]')
        compare(JSON.stringify(sb.partSpec("ADDER", { size: 2 }).outs), '["S0","S1","COUT"]')
        var clock = sb.partSpec("CLOCK", {})
        compare(JSON.stringify([clock.ins, clock.outs]), '[[],["CLK"]]', "a clock: no inputs, CLK out")
        var big = sb.partSpec("ADDER", { size: 8 })
        verify(big.ins.length + big.outs.length <= sb.maxPins, "an 8-bit adder fits the pin pool")
    }

    // only parts whose pins can change (settings / custom) carry the full pin pool
    function test_pinPoolOnlyWhereNeeded() {
        var a = H.place(sb, "AND", 100, 100), i = H.place(sb, "INPUT", 20, 300), l = H.place(sb, "LATCH", 300, 300)
        var ad = H.place(sb, "ADDER", 500, 100), d = H.place(sb, "DFF", 500, 400)
        compare(a.pinRepeater.count, 3, "AND: exactly its pins")
        compare(i.pinRepeater.count, 1, "INPUT: exactly its pin")
        compare(l.pinRepeater.count, 4, "LATCH: exactly its pins")
        compare(ad.pinRepeater.count, sb.maxPins, "ADDER: pool (bits can change)")
        compare(d.pinRepeater.count, sb.maxPins, "DFF: pool (SET/RESET can be added)")
        sb.setCustomLibrary({ x: { inputs: ["A"], outputs: ["Y"], deps: [] } }, "")
        var c = H.place(sb, "CUSTOM", 700, 300, { name: "x" })
        compare(c.pinRepeater.count, sb.maxPins, "CUSTOM: pool (library edits can change pins)")
    }

    // getNetlist() (one net computation) must equal the four separate getters
    function test_netlistMatchesGetters() {
        var A = H.place(sb, "INPUT", 20, 100), B = H.place(sb, "INPUT", 20, 300)
        var x = H.place(sb, "XOR", 300, 200), y = H.place(sb, "OUTPUT", 600, 200)
        H.wireFrom(sb, H.pin(A, 0), H.pin(x, 0))
        H.wireFrom(sb, H.pin(B, 0), H.pin(x, 1))
        H.wireFrom(sb, H.pin(x, 2), H.pin(y, 0))
        var nl = sb.getNetlist()
        compare(JSON.stringify(nl.nets), JSON.stringify(sb.getNets()))
        compare(JSON.stringify(nl.gates), JSON.stringify(sb.getGates()))
        compare(JSON.stringify(nl.inputs), JSON.stringify(sb.getInputs()))
        compare(JSON.stringify(nl.outputs), JSON.stringify(sb.getOutputs()))
    }

    // simple gate names sit inside the plastic body (clear of its edge), centered, and never touch a pin
    function test_gateNamesClearOfPins() {
        for (var i = 0; i < sb.simpleKinds.length; ++i) {
            var g = H.place(sb, sb.simpleKinds[i], 40 + (i % 4) * 150, 40 + Math.floor(i / 4) * 120)
            var label = findChild(g, "nameLabel")
            verify(label !== null && label.visible, g.kind + " has a name")
            compare(label.text, g.kind)
            verify(label.x >= label.boxLeft - 0.5 && label.x + label.width <= label.boxRight + 0.5,
                   g.kind + " label inside the body (" + label.x + ".." + (label.x + label.width) + " in "
                   + label.boxLeft + ".." + label.boxRight + ")")
            var cx = label.x + label.width / 2
            verify(Math.abs(cx - (label.boxLeft + label.boxRight) / 2) < 0.5, g.kind + " name centered in the body interior")
            for (var p = 0; p < g.inCount + g.outCount; ++p) {
                var pin = H.pin(g, p)
                var overlapX = pin.x < label.x + label.width && label.x < pin.x + pin.width
                var overlapY = pin.y < label.y + label.height && label.y < pin.y + pin.height
                verify(!(overlapX && overlapY), g.kind + " name clear of pin " + p)
            }
        }
    }

    function test_dffBoxSize() {
        var d = H.place(sb, "DFF", 100, 100)
        verify(d.width >= 100, "DFF width " + d.width)
        compare(d.height, 70, "DFF height")
    }

    function test_settingsKeepWiresByLabel() {
        var ad = H.place(sb, "ADDER", 400, 300), inA = H.place(sb, "INPUT", 50, 300)
        var oC = H.place(sb, "OUTPUT", 700, 300), inB = H.place(sb, "INPUT", 50, 500)
        var wB0 = H.wireFrom(sb, H.pin(inA, 0), sb.pinByLabel(ad, "B0"))
        var wC = H.wireFrom(sb, sb.pinByLabel(ad, "COUT"), H.pin(oC, 0))
        var dep = sb.undoDepth
        sb.setParams(ad, { size: 2 })
        verify(ad.inCount === 5 && ad.outCount === 3, "adder grew to 2 bits")
        verify(wB0.b === sb.pinByLabel(ad, "B0") && wB0.b.pinIndex === 2, "B0 wire followed its label")
        compare(wC.a, sb.pinByLabel(ad, "COUT"), "COUT wire followed its label")
        compare(sb.getNetlist().gates[0].inputs[2], "a", "B0 still on input A's net")
        var wB1 = H.wireFrom(sb, H.pin(inB, 0), sb.pinByLabel(ad, "B1"))
        sb.setParams(ad, { size: 1 })
        verify(wB1.b === null && wB0.b === sb.pinByLabel(ad, "B0"), "shrinking frees the B1 wire, B0 kept")
        sb.undo()
        verify(ad.spec.params.size === 2 && wB1.b === sb.pinByLabel(ad, "B1"), "undo restores the size and the B1 wire")
        sb.undo(); sb.undo()
        verify(ad.spec.params.size === 1 && wB0.b === sb.pinByLabel(ad, "B0") && sb.undoDepth === dep, "undo back to 1 bit")
        sb.undo()
        verify(sb.wires.indexOf(wC) < 0, "an older undo step still works after settings changes")
    }

    function test_settingsBox() {
        var ad = H.place(sb, "ADDER", 400, 300), inA = H.place(sb, "INPUT", 50, 300)
        sb.select("gate", ad)
        compare(sb.settingsPart, ad, "settings box shows for the adder")
        sb.changeParam(ad, "size", 3)
        verify(ad.spec.params.size === 3 && ad.inCount === 7, "settings change applies")
        sb.select("gate", inA)
        compare(sb.settingsPart, inA, "INPUT has settings (its width)")
        var and = H.place(sb, "AND", 100, 600)
        compare(sb.settingsPart, null, "simple gates have no settings")
        var sh = H.place(sb, "SHIFTER", 600, 600)
        sb.changeParam(sh, "op", "ROR")
        compare(sh.spec.title, "ROR 4b", "shifter op change")
        var ff = H.place(sb, "DFF", 800, 600)
        sb.changeParam(ff, "setReset", true)
        verify(ff.inCount === 4 && sb.pinByLabel(ff, "RESET") !== null, "DFF set/reset pins")
        var clk = H.place(sb, "CLOCK", 150, 100)
        verify(sb.settingsPart === clk, "the clock has settings (its speed)")
        compare(clk.spec.params.halfPeriod, 10, "default: switches every 10 ticks")
        var spin = findChild(sb.contentItem, "halfPeriodSpin")
        verify(spin !== null && spin.visible && spin.value === 10, "the settings box shows it")
        sb.changeParam(clk, "halfPeriod", 4)
        verify(clk.spec.params.halfPeriod === 4 && spin.value === 4, "speed change applies")
        var info = sb.hoverInfo({ kind: "part", ref: clk })
        verify(info.title === "CLOCK" && info.lines[0].indexOf("every 4 ticks") > 0, "hover card: " + info.lines[0])
        verify(info.lines.some(function(l) { return l.indexOf("Out: CLK=") === 0 }), "and its output value")
    }
}
