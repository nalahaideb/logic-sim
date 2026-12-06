import QtQuick
import QtTest
import "Helpers.js" as H

// The hover info window: delay, what it shows for wires and complex parts, when it hides,
// and that it stays off while a submitted circuit is evaluated.
SandboxTestCase {
    name: "Hover"
    when: windowShown

    function card() {
        var c = findChild(sb.contentItem, "hoverCard")
        verify(c !== null, "hover card exists")
        return c
    }

    // rest the mouse (no button) on board point (x, y)
    function restOnBoard(x, y) {
        var v = sb.board.mapToItem(sb.viewportItem, x, y)
        mouseMove(sb.viewportItem, v.x - 3, v.y)
        mouseMove(sb.viewportItem, v.x, v.y)
    }

    function restOnPart(g) {
        mouseMove(g, g.width / 2 - 3, g.height / 2)
        mouseMove(g, g.width / 2, g.height / 2)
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
        var p = H.midOfSegment(sb.routeOf(c.w), 40, false)
        restOnBoard(p.x, p.y)
        tryVerify(function() { return card().visible }, 3000, "wire hover shows the card")
        verify(card().text.indexOf("Net a") === 0 && card().text.indexOf("Value: 1") > 0, card().text)
        var v = sb.board.mapToItem(sb.viewportItem, p.x, p.y)
        verify(card().x > v.x && card().y > v.y, "card next to the cursor")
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
