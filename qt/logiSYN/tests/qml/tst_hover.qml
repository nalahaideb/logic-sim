import QtQuick
import QtTest
import "Helpers.js" as H

// Hover: the docked oscilloscope for wires (lit at once, only for fully connected ones), the card for
// complex parts (after a delay), when they go dark / hide, and that they stay off while a submitted
// circuit is evaluated.
SandboxTestCase {
    name: "Hover"
    when: windowShown

    function card() {
        var c = findChild(sb.contentItem, "hoverCard")
        verify(c !== null, "hover card exists")
        return c
    }

    function scope() {
        var s = findChild(sb.contentItem, "oscilloscope")
        verify(s !== null, "oscilloscope exists")
        return s
    }

    // Rest the mouse (no button) on a spot. It moves there, waits a frame and moves there again: in a
    // fresh test window the first frame after the test's mouse moves drops the hover (the test's
    // moves don't update where Qt thinks the real cursor is). The sidebar used to repaint all the
    // time, which happened to put it back.
    function rest(item, x, y) {
        mouseMove(item, x - 3, y)
        mouseMove(item, x, y)
        wait(30)
        mouseMove(item, x, y)
    }

    // rest the mouse on board point (x, y)
    function restOnBoard(x, y) {
        var v = sb.board.mapToItem(sb.viewportItem, x, y)
        rest(sb.viewportItem, v.x, v.y)
    }

    function restOnPart(g) {
        rest(g, g.width / 2, g.height / 2)
    }

    // A -> AND.A wire with preview values from "C++"
    function wiredInput() {
        var a = H.place(sb, "INPUT", 40, 100), and = H.place(sb, "AND", 400, 100)
        var w = H.wireFrom(sb, H.pin(a, 0), H.pin(and, 0))
        sb.applySimState({ a: "1", n0: "?", n1: "0" }, {}, "", "preview")
        return { a: a, and: and, w: w }
    }

    function test_formatValue() {
        compare(sb.formatValue("1"), "1")
        compare(sb.formatValue("?"), "?")
        compare(sb.formatValue(undefined), "—")
        compare(sb.formatValue("1011"), "0b1011 = 11 (0xB)", "future multi-bit string")
        compare(sb.formatValue(["1", "0", "1", "1"]), "0b1011 = 11 (0xB)", "future multi-bit array")
        compare(sb.formatValue("1?11"), "0b1?11", "unknown bits: no number")
    }

    function test_describe() {
        var ad = H.place(sb, "ADDER", 300, 100, { size: 4 })
        var info = sb.hoverInfo({ kind: "part", ref: ad })
        compare(info.title, "ADDER 4b")
        verify(info.lines[0].indexOf("4-bit adder") === 0, info.lines[0])
        verify(info.lines.some(function(l) { return l.indexOf("In:  A0=") === 0 }), "input values")
        verify(info.lines.some(function(l) { return l.indexOf("Out: S0=") === 0 && l.indexOf("COUT=") > 0 }), "output values")
        var ff = H.place(sb, "JKFF", 300, 400, { falling: true, setReset: true })
        var ffLine = sb.hoverInfo({ kind: "part", ref: ff }).lines[0]
        verify(ffLine.indexOf("falling clock edge") > 0 && ffLine.indexOf("SET / RESET") > 0, ffLine)
    }

    function test_customContents() {
        sb.setCustomLibrary({ full_adder: { inputs: ["A", "B", "CIN"], outputs: ["S", "COUT"], deps: ["half_adder"],
                                            parts: { OR: 1, half_adder: 2 } } }, "")
        var fa = H.place(sb, "CUSTOM", 300, 100, { name: "full_adder" })
        var info = sb.hoverInfo({ kind: "part", ref: fa })
        compare(info.title, "full_adder")
        compare(info.lines[0], "Custom circuit: A, B, CIN → S, COUT")
        compare(info.lines[1], "Contains: 2 × half_adder, 1 × OR")
    }

    function test_wireInfo() {
        var c = wiredInput()
        var info = sb.hoverInfo({ kind: "wire", ref: c.w })
        compare(info.title, "Net a")
        compare(info.lines[0], "Value: 1  (preview)")
        compare(info.lines[1], "Connects: A, AND.A")
        var loose = H.wireFrom(sb, { x: 200, y: 500 }, { x: 260, y: 560 })
        compare(sb.hoverInfo({ kind: "wire", ref: loose }).lines[0], "Not connected to anything")
    }

    function test_partHoverDelayAndHide() {
        var ad = H.place(sb, "ADDER", 300, 200)
        sb.select(null)
        restOnPart(ad)
        wait(1000)
        verify(!card().visible, "hidden before the delay")
        tryVerify(function() { return card().visible }, 2000, "shown after about 1.5 s")
        verify(card().text.indexOf("adder") > 0, card().text)
        mouseMove(sb.viewportItem, 700, 600)         // empty canvas
        tryVerify(function() { return !card().visible }, 1000, "moving away hides it")

        restOnPart(ad)
        tryVerify(function() { return card().visible }, 3000)
        mousePress(ad, ad.width / 2, ad.height / 2)
        verify(!card().visible, "a press hides it")
        mouseRelease(ad, ad.width / 2, ad.height / 2)
    }

    function test_wireHover() {
        var c = wiredInput()
        verify(scope().visible, "docked: always on screen")
        compare(scope().text, "", "dark until it reads a wire")
        compare(scope().x, 18, "bottom left")
        compare(scope().y + scope().height, scope().parent.height - 18, "bottom left")
        var w = scope().width, h = scope().height
        var p = H.midOfSegment(sb.routeOf(c.w), 40, false)
        restOnBoard(p.x, p.y)
        tryVerify(function() { return scope().text !== "" }, 500, "lights at once, no delay")
        verify(!card().visible, "not the part card")
        compare(scope().text, "BITS = 1\nVAL  = 1\nTO   = AND\nFROM = A")
        verify(scope().width === w && scope().height === h, "same size lit or dark")
        mouseMove(sb.viewportItem, 700, 600)         // empty canvas
        tryCompare(scope(), "text", "", 1000, "moving away: dark again")
    }

    // a wire that isn't fully connected, and any wire during a submitted simulation: dark
    function test_scopeStaysDark() {
        var loose = H.wireFrom(sb, { x: 200, y: 500 }, { x: 260, y: 560 })
        var p = H.midOfSegment(sb.routeOf(loose), 20, false) || H.midOfSegment(sb.routeOf(loose), 20, true)
        restOnBoard(p.x, p.y)
        wait(200)
        compare(scope().text, "", "not fully connected")
        var c = wiredInput()
        sb.applySimState({ a: "1" }, {}, 5, "idle")    // a submitted circuit (instant mode) is active
        var q = H.midOfSegment(sb.routeOf(c.w), 40, false)
        restOnBoard(q.x, q.y)
        wait(200)
        compare(scope().text, "", "dark during a simulation")
    }

    // what the oscilloscope says: width, value (decimal for a bus), where the net goes and comes from
    function test_scopeInfo() {
        var b = H.place(sb, "INPUT", 40, 100, { bits: 8 }), y = H.place(sb, "OUTPUT", 400, 100, { bits: 8 })
        var w = H.wireFrom(sb, H.pin(b, 0), H.pin(y, 0))
        var vals = {}
        for (var k = 0; k < 8; ++k)
            vals["a[" + k + "]"] = k === 7 ? "1" : "0"
        sb.applySimState(vals, {}, "", "preview")
        var info = sb.scopeInfo({ kind: "wire", ref: w })
        compare(info.bits, 8)
        compare(info.value, "128", "a bus value in decimal")
        compare(JSON.stringify(info.to), '["Y0"]')
        compare(JSON.stringify(info.from), '["A"]')
        vals["a[3]"] = "?"
        sb.applySimState(vals, {}, "", "preview")
        compare(sb.scopeInfo({ kind: "wire", ref: w }).value, "?", "a bit not guaranteed: no number")

        // one net into several parts, through a junction: each part named once
        var x = H.place(sb, "INPUT", 40, 400), g1 = H.place(sb, "AND", 400, 300), g2 = H.place(sb, "AND", 400, 500)
        var wx = H.wireFrom(sb, H.pin(x, 0), H.pin(g1, 0))
        H.branch(sb, H.midOfSegment(sb.routeOf(wx), 20, true) || H.midOfSegment(sb.routeOf(wx), 20, false), H.pin(g2, 1))
        compare(sb.junctions.length, 1)
        info = sb.scopeInfo({ kind: "junction", ref: sb.junctions[0] })
        compare(JSON.stringify(info.to), '["AND"]')
        compare(JSON.stringify(info.from), '["B"]')
        compare(info.value, "", "not simulated: no value")

        var loose = H.wireFrom(sb, { x: 600, y: 700 }, { x: 700, y: 760 })
        info = sb.scopeInfo({ kind: "wire", ref: loose })
        verify(info.value === "" && info.to.length === 0 && info.from.length === 0, "loose wire: nothing")

        // long lists end in "+n" so the screen keeps its width
        var s = scope()
        compare(s.fitNames(["AND", "OR"]), "AND OR")
        compare(s.fitNames(["AND", "OR", "XOR", "NAND"]), "AND OR +2")
        compare(s.fitNames(["half_adder", "full_adder", "OR"]), "half_adde +2", "a name too long is cut")
        verify(s.fitNames(["AND", "OR", "XOR", "NAND"]).length <= s.valueColumns)
    }

    function test_simpleGateHasNoCard() {
        var and = H.place(sb, "AND", 300, 200)
        restOnPart(and)
        wait(2200)
        verify(!card().visible, "simple gates have no hover window")
    }

    function test_offDuringEvaluation() {
        var ad = H.place(sb, "ADDER", 300, 200)
        sb.applySimState({}, {}, 5, "idle")         // a submitted circuit (instant mode) is active
        verify(sb.evaluating)
        restOnPart(ad)
        wait(2200)
        verify(!card().visible, "no hover window during instant / step evaluation")
        sb.applySimState({}, {}, "", "preview")      // the layout changed: back to the preview
        verify(!sb.evaluating)
        restOnPart(ad)
        tryVerify(function() { return card().visible }, 3000, "works again in the preview")
        sb.applySimState({}, {}, 7, "running")       // evaluation starts while it is shown
        verify(!card().visible, "hidden as soon as evaluation starts")
    }
}
