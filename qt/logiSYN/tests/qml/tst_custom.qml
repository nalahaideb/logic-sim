import QtQuick
import QtTest
import "Helpers.js" as H

// Custom circuits on the QML side: library, custom parts, layout save/load, the editor window.
// (Saving files and simulating them is tst_customlibrary / tst_integration.)
SandboxTestCase {
    name: "Custom"

    readonly property var library: ({
        half_adder: { inputs: ["A", "B"], outputs: ["S", "C"], deps: [] },
        full_adder: { inputs: ["A", "B", "CIN"], outputs: ["S", "COUT"], deps: ["half_adder"] }
    })

    function test_customSectionAndParts() {
        sb.setCustomLibrary(library, "/tmp/circuits")
        var tiles = sb.sectionTiles("custom")
        compare(tiles.length, 2)
        verify(tiles[0].label === "full_adder" && tiles[0].kind === "CUSTOM", "tiles sorted by name")

        var ha = H.place(sb, "CUSTOM", 400, 300, { name: "half_adder" })
        verify(ha.inCount === 2 && ha.outCount === 2 && ha.spec.title === "half_adder", "pins and title from the library")
        var hin = H.place(sb, "INPUT", 50, 300), hout = H.place(sb, "OUTPUT", 700, 300)
        var wA = H.wireFrom(sb, H.pin(hin, 0), sb.pinByLabel(ha, "A"))
        var wC = H.wireFrom(sb, sb.pinByLabel(ha, "C"), H.pin(hout, 0))
        var entry = sb.getGates().filter(function(e) { return e.type === "CUSTOM" })[0]
        verify(entry.params.name === "half_adder" && entry.pins.A === "a" && entry.pins.C === sb.getOutputs()[0].net
               && ("B" in entry.pins) && ("S" in entry.pins), "getGates binds custom pins by port name")

        // the circuit is edited elsewhere: ports reordered, C renamed
        sb.setCustomLibrary({ half_adder: { inputs: ["B", "A"], outputs: ["S", "CARRY"], deps: [] } })
        verify(wA.b === sb.pinByLabel(ha, "A") && sb.pinByLabel(ha, "A").pinIndex === 1, "wire follows port A to its new position")
        verify(wC.a === null && sb.pinByLabel(ha, "CARRY") !== null, "wire on the removed port C comes loose")

        compare(sb.placedCount("half_adder"), 1)
        sb.message = ""
        sb.requestDelete("half_adder")
        verify(sb.message.indexOf("Remove the 1 placed") === 0, "delete blocked while placed: " + sb.message)
        sb.deleteGate(ha)
        compare(sb.placedCount("half_adder"), 1, "a deleted copy still counts (undo could bring it back)")
    }

    function test_busPorts() {
        sb.setCustomLibrary({ and4: { inputs: ["A"], outputs: ["Y"], inputWidths: [4], outputWidths: [1], deps: [], parts: { AND: 3 } } }, "")
        var u = H.place(sb, "CUSTOM", 300, 200, { name: "and4" })
        compare(sb.pinByLabel(u, "A").bits, 4, "custom bus port")
        var x = H.place(sb, "INPUT", 40, 200, { bits: 4 })
        var w = H.wireFrom(sb, H.pin(x, 0), sb.pinByLabel(u, "A"))
        compare(w.b, sb.pinByLabel(u, "A"), "4-bit INPUT connects to the 4-bit port")
        var entry = sb.getGates()[0]
        compare(JSON.stringify(entry.pins), '{"A[0]":"a[0]","A[1]":"a[1]","A[2]":"a[2]","A[3]":"a[3]","Y":"n0"}',
                "bus ports are bound bit by bit")

        var ed = makeSandbox({ editorMode: true, editName: "" })
        var a = H.place(ed, "INPUT", 40, 100, { bits: 4 }), y = H.place(ed, "OUTPUT", 400, 100)
        var ports = ed.portsOf("INPUT")
        compare(JSON.stringify(ports), '[{"name":"A","net":"a","bits":4,"nets":["a[0]","a[1]","a[2]","a[3]"]}]')
        compare(JSON.stringify(ed.portsOf("OUTPUT")), '[{"name":"Y0","net":"n0"}]', "1-bit ports keep the old shape")
    }

    function test_layoutRoundTrip() {
        var x1 = H.place(sb, "INPUT", 50, 100), x2 = H.place(sb, "INPUT", 50, 300)
        var xa = H.place(sb, "AND", 300, 180), xo = H.place(sb, "OUTPUT", 600, 180), xo2 = H.place(sb, "OUTPUT", 600, 400)
        H.wireFrom(sb, H.pin(x1, 0), H.pin(xa, 0))
        H.wireFrom(sb, H.pin(x2, 0), H.pin(xa, 1))
        var xw = H.wireFrom(sb, H.pin(xa, 2), H.pin(xo, 0))
        H.branch(sb, H.midOfSegment(sb.routeOf(xw), 60, false), H.pin(xo2, 0))
        H.wireFrom(sb, { x: 200, y: 600 }, { x: 260, y: 650 })     // a fully loose wire
        x1.label = "CLK"
        var lay = sb.exportLayout(), before = JSON.stringify(sb.getNetlist())
        sb.importLayout(JSON.parse(JSON.stringify(lay)))
        verify(sb.gates.length === 5 && sb.junctions.length === 1 && sb.wires.length === lay.wires.length, "parts, junction, wires rebuilt")
        compare(sb.undoDepth, 0, "a loaded layout starts with no undo history")
        compare(JSON.stringify(sb.getNetlist()), before, "identical netlist after the round trip")
        verify(sb.gates[0].label === "CLK" && sb.wires.some(function(w) { return !w.a && !w.b }), "labels and loose wires survive")
        var nx = H.place(sb, "INPUT", 50, 500)
        verify(nx.label === "B" || nx.label === "C", "new INPUT label skips used ones: " + nx.label)
    }

    function test_editorRules() {
        var ed = makeSandbox({ editorMode: true, editName: "" })
        compare(ed.title, "Custom circuit: new")
        ed.setCustomLibrary(library, "/tmp/circuits")
        compare(ed.editorHint, "Give the circuit a name.")
        verify(ed.editorProblem("nand").indexOf("built-in") > 0, "reserved name")
        verify(ed.editorProblem("Half_Adder").indexOf("already exists") > 0, "existing name, any case")
        verify(ed.editorProblem("9x").indexOf("start with a letter") > 0, "pattern")
        verify(ed.editorProblem("my_xor").indexOf("at least one INPUT") >= 0, "needs ports")

        var ea = H.place(ed, "INPUT", 50, 300), eb = H.place(ed, "INPUT", 50, 100)
        var ex = H.place(ed, "XOR", 300, 180), ey = H.place(ed, "OUTPUT", 600, 180)
        H.wireFrom(ed, H.pin(ea, 0), H.pin(ex, 0))
        H.wireFrom(ed, H.pin(eb, 0), H.pin(ex, 1))
        H.wireFrom(ed, H.pin(ex, 2), H.pin(ey, 0))
        compare(ed.editorProblem("my_xor"), "", "Done allowed")
        verify(ed.hasSettings("INPUT") && sb.hasSettings("INPUT"), "INPUT / OUTPUT have settings everywhere (bits)")

        ed.message = ""
        ed.renamePort(ea, "n3")
        verify(ea.label === "A" && ed.message.indexOf("internal net") > 0, "n3 rejected")
        ed.renamePort(ea, "b")
        compare(ea.label, "A", "duplicate (any case) rejected")
        ed.renamePort(ea, "CIN")
        compare(ea.label, "CIN", "renamed")
        var ports = ed.portsOf("INPUT")
        verify(ports.length === 2 && ports[0].name === "B" && ports[1].name === "CIN" && ports[1].net === "cin",
               "ports top to bottom, with nets: " + JSON.stringify(ports))
    }

    function test_editorDoneAndCancel() {
        var ed = makeSandbox({ editorMode: true, editName: "" })
        ed.setCustomLibrary(library, "/tmp/circuits")
        var a = H.place(ed, "INPUT", 50, 100), x = H.place(ed, "NOT", 300, 100), y = H.place(ed, "OUTPUT", 600, 100)
        H.wireFrom(ed, H.pin(a, 0), H.pin(x, 0))
        H.wireFrom(ed, H.pin(x, 1), H.pin(y, 0))

        var got = null
        ed.editor_done.connect(function(n, i, o, nl, lay) { got = { n: n, i: i, o: o, nl: nl, lay: lay } })
        ed.finishEditor("nand")
        compare(got, null, "Done refused for a reserved name")
        ed.finishEditor("my_not")
        verify(got !== null, "editor_done emitted")
        verify(got.n === "my_not" && got.i.length === 1 && got.o[0].name === "Y0" && got.nl.gates[0].type === "NOT"
               && got.lay.gates.length === 3, "carries name, ports, netlist and layout")

        var cancelled = false
        ed.editor_cancel.connect(function() { cancelled = true })
        ed.requestCancel()
        verify(!cancelled && ed.confirmOpen, "Cancel with changes asks first")
        ed.answerConfirm(true)
        verify(cancelled, "Yes -> editor_cancel")
    }

    function test_editorHidesEditedCircuit() {
        var ed = makeSandbox({ editorMode: true, editName: "half_adder" })
        ed.setCustomLibrary(library, "/tmp/circuits")
        compare(ed.title, "Custom circuit: half_adder")
        compare(ed.sectionTiles("custom").length, 0, "the edited circuit and anything containing it are hidden")
        verify(ed.editorProblem("half_adder").indexOf("at least one") >= 0, "editing may keep its own name")
    }
}
