import QtQuick
import QtTest
import logic_sim
import "Helpers.js" as H

// The look of the Sandbox, as a safety net for UI changes:
//  - snapshots: what the window, every part kind and every overlay show, pixel for pixel, compared with
//    tests/qml/snapshots/*.png (rewrite them with LOGISYN_UPDATE_SNAPSHOTS=1 after an intended change);
//  - text: no visible text runs outside its own box or the panel / button / part it sits in, overlaps
//    another text or a pin, or is smaller than minTextPx on screen (preview icons excepted).
SandboxTestCase {
    name: "Look"
    when: windowShown

    // a bigger window than the other tests: room for every part kind at once
    function init() {
        sb = makeSandbox({ width: 1400, height: 1000 })
    }

    /// Smallest text allowed on screen at 100% zoom.
    readonly property int minTextPx: Theme.fontMin

    // ------------------------------------------------------------------ scene

    /// One of every part (with settings variants), wires (1-bit, loose, bus, junction) and sim values.
    function buildScene() {
        sb.setCustomLibrary({ half_adder: { inputs: ["A", "B"], outputs: ["SUM", "CARRY"], deps: [] } }, "/tmp/circuits")
        var parts = {}
        var kinds = ["AND", "NAND", "OR", "NOR", "XOR", "XNOR", "NOT", "BUF", "INPUT", "OUTPUT",
                     "ADDER", "MUX", "SHIFTER", "REGISTER", "DFF", "TFF", "JKFF", "SRFF", "LATCH",
                     "SPLITTER", "MERGER", "CUSTOM"]
        var params = { ADDER: { size: 4 }, MUX: { width: 4, bits: 2 }, SHIFTER: { op: "ROL", size: 4 },
                       REGISTER: { size: 4 }, TFF: { falling: true }, JKFF: { setReset: true },
                       SPLITTER: { bits: 4 }, MERGER: { bits: 4 }, CUSTOM: { name: "half_adder" } }
        // flow layout by real part size, inside the visible canvas and below the toolbar (it floats over
        // the canvas: a part under it would have toolbar pixels in its snapshot). Moves keep to the
        // 20 px dot grid, so the dots behind each part stay the same.
        var x = 30, y = 70, rowH = 0
        for (var i = 0; i < kinds.length; ++i) {
            var spec = sb.partSpec(kinds[i], params[kinds[i]] || sb.defaultParams(kinds[i]))
            if (x + spec.width > 1150) { x = 30; y += rowH + 50; rowH = 0 }
            parts[kinds[i]] = H.place(sb, kinds[i], x, y, params[kinds[i]])
            verify(parts[kinds[i]] !== null, kinds[i] + " placed")
            x += spec.width + 50
            rowH = Math.max(rowH, spec.height)
        }
        // wires: INPUT -> AND (1-bit, with sim value), a loose wire, a bus, a branch with a junction
        var bin = H.place(sb, "INPUT", 30, 800, { bits: 8 }), bout = H.place(sb, "OUTPUT", 500, 800, { bits: 8 })
        H.wireFrom(sb, H.pin(parts.INPUT, 0), H.pin(parts.AND, 0))
        H.wireFrom(sb, H.pin(parts.OUTPUT, 0), { x: parts.OUTPUT.x + 40, y: parts.OUTPUT.y + 90 })
        var bus = H.wireFrom(sb, H.pin(bin, 0), H.pin(bout, 0))
        var mid = H.midOfSegment(sb.routeOf(bus), 40, false)
        H.branch(sb, mid, H.pin(parts.SPLITTER, 0))
        sb.setInputValue(bin, 200)
        sb.toggleInput(parts.INPUT)
        sb.applySimState({ a: "1" }, {}, "", "preview")
        parts.busIn = bin
        parts.busOut = bout
        sb.setZoom(1)
        sb.select(null)          // drawing wires selects things; the ring / glow animations would make shots differ
        return parts
    }

    // ------------------------------------------------------------------ snapshots

    /// Lets bindings, layouts and popups catch up after a state change.
    /// Canvases paint asynchronously: wait for a frame (capped: on a still scene no frame comes and
    /// waitForRendering would sit out its whole default 5 s timeout).
    function settle(win) {
        wait(30)
        waitForRendering(win.contentItem, 300)
        wait(30)
    }

    function helpPanel(win) {
        var button = findChild(win.contentItem, "helpButton")
        for (var i = 0; i < button.data.length; ++i)
            if (button.data[i].objectName === "helpPanel")
                return button.data[i]
        return null
    }

    function snap(item, name) {
        settle(sb)
        var problem = snapshots.check(item, name)
        verify(problem === "", name + ": " + problem)
    }

    function test_snapshotEmptyWindow() {
        snap(sb.contentItem, "window_empty")
        mouseClick(findChild(sb.contentItem, "header_complex"))
        snap(sb.contentItem, "window_complex_open")
    }

    function test_snapshotParts() {
        var parts = buildScene()
        for (var k in parts)
            snap(parts[k], "part_" + k)
        snap(sb.viewportItem, "canvas_scene")
    }

    function test_snapshotOverlays() {
        var parts = buildScene()
        // settings box of each kind with settings (the selection ring is outside it, so not in the shot)
        var withSettings = ["INPUT", "busIn", "OUTPUT", "ADDER", "MUX", "SHIFTER", "REGISTER", "JKFF", "SPLITTER"]
        var box = findChild(sb.contentItem, "settingsBox")
        for (var i = 0; i < withSettings.length; ++i) {
            sb.select("gate", parts[withSettings[i]])
            tryVerify(function() { return box.visible && box.width > 0 }, 2000)
            snap(box, "settings_" + withSettings[i])
        }
        sb.select(null)
        // hover card of a complex part
        var card = findChild(sb.contentItem, "hoverCard")
        sb.hoverPos = Qt.point(300, 300)
        sb.hoverTarget = { kind: "part", ref: parts.MUX }
        sb.hoverShown = true
        tryVerify(function() { return card.visible && card.width > 0 }, 2000)
        snap(card, "hover_mux")
        sb.hoverShown = false
        // timed notice, toolbar status
        sb.showMessage("Saved \"half_adder\" to /tmp/circuits")
        snap(findChild(sb.contentItem, "messageText").parent, "message")
        sb.applySimState({}, {}, "42", "oscillation")
        snap(findChild(sb.contentItem, "toolbar"), "toolbar_status")
        // help panel
        sb.toggleHelp()
        var help = helpPanel(sb)
        tryVerify(function() { return sb.helpOpen && help.contentItem.height > 0 }, 2000)
        snap(help.contentItem.parent, "help_panel")
        sb.toggleHelp()
    }

    // the selection indicator (animated, so frozen for the shot)
    function test_selection() {
        var g = H.place(sb, "AND", 200, 200), box = H.place(sb, "MUX", 400, 200)
        sb.select("gate", g)
        var ring = findChild(g, "partSelection")
        verify(ring !== null && ring.visible, "selected part shows its indicator")
        verify(!findChild(box, "partSelection").visible, "the other part doesn't")
        compare(ring.width, g.width)
        compare(ring.pad, 7)
        verify(Qt.colorEqual(ring.color, sb.selectColor), "selection colour")
        ring.animated = false
        sb.viewportItem.forceActiveFocus()
        snap(ring.children[0], "selection_ring")
        sb.select("gate", box)
        verify(!ring.visible && findChild(box, "partSelection").visible, "selection moves")
        var icon = findChild(findChild(sb.contentItem, "tile_AND"), "partSelection")
        verify(icon === null, "palette icons have no indicator")
    }

    // the selected net's glow (animated, so frozen for the shot)
    function test_netGlow() {
        var a = H.place(sb, "INPUT", 100, 200), g = H.place(sb, "AND", 400, 300)
        var w = H.wireFrom(sb, H.pin(a, 0), H.pin(g, 0))
        var glow = sb.selectionLayer
        sb.select(null)
        verify(!glow.active, "nothing selected: no glow")
        sb.select("wire", w)
        verify(glow.active, "selected wire: glow")
        verify(Qt.colorEqual(glow.color, sb.selectColor), "selection colour")
        glow.animated = false
        compare(glow.pulse, 0, "frozen at rest")
        snap(sb.viewportItem, "selection_glow")
        sb.select("gate", g)
        verify(!glow.active, "a selected part has its own indicator, not the glow")
    }

    // the help panel opens under "?" but never over the sidebar, whatever the toolbar / window width
    function test_helpStaysOnCanvas() {
        var cases = [{ w: 1000, mode: "instant", status: "" }, { w: 1000, mode: "step", status: "" },
                     { w: 1000, mode: "instant", status: "oscillation" }, { w: 760, mode: "step", status: "" }]
        for (var i = 0; i < cases.length; ++i) {
            var c = cases[i], win = makeSandbox({ width: c.w, height: 720 })
            win.evalMode = c.mode
            win.applySimState({}, {}, c.status ? "42" : "", c.status)
            settle(win)
            win.toggleHelp()
            var panel = helpPanel(win)
            tryVerify(function() { return panel.opened }, 2000)
            settle(win)
            var box = panel.contentItem.parent.mapToItem(null, 0, 0, panel.width, panel.height)
            var vp = win.viewportItem.mapToItem(null, 0, 0, win.viewportItem.width, win.viewportItem.height)
            var what = c.w + " px, " + c.mode + (c.status ? ", " + c.status : "")
            verify(box.x >= vp.x - 0.5, what + ": panel left " + box.x + " is over the sidebar (canvas starts at " + vp.x + ")")
            verify(box.x + box.width <= vp.x + vp.width + 0.5, what + ": panel runs off the canvas")
            checkText(win, "help panel, " + what)
            win.toggleHelp()
        }
    }

    function test_snapshotEditor() {
        var ed = makeSandbox({ editorMode: true, editName: "", width: 1400, height: 1000 })
        snap(ed.contentItem, "window_editor")
    }

    // ------------------------------------------------------------------ text

    function isText(o) {
        return o && o.hasOwnProperty("contentWidth") && o.hasOwnProperty("font")
                 && o.hasOwnProperty("horizontalAlignment") && typeof o.text === "string"
    }
    function isBox(o) {   // a Rectangle that draws something: the panel / button / part a text sits in
        return o && o.hasOwnProperty("radius") && o.hasOwnProperty("border") && o.hasOwnProperty("gradient")
                 && (o.color.a > 0 || o.border.width > 0)
    }
    function partOf(o) {
        for (var p = o; p; p = p.parent)
            if (p.hasOwnProperty("pinRepeater"))
                return p
        return null
    }
    function boxOf(o) {
        for (var p = o.parent; p; p = p.parent)
            if (isBox(p) || p.hasOwnProperty("pinRepeater"))
                return p
        return null
    }
    function scaleOf(o) {
        var s = 1
        for (var p = o; p; p = p.parent)
            s *= p.scale
        return s
    }
    /// What the text paints, in scene coordinates.
    function paintedRect(t) {
        var dx = t.horizontalAlignment & Qt.AlignRight ? t.width - t.contentWidth
               : t.horizontalAlignment & Qt.AlignHCenter ? (t.width - t.contentWidth) / 2 : 0
        var dy = t.verticalAlignment & Qt.AlignBottom ? t.height - t.contentHeight
               : t.verticalAlignment & Qt.AlignVCenter ? (t.height - t.contentHeight) / 2 : 0
        return t.mapToItem(null, dx, dy, t.contentWidth, t.contentHeight)
    }
    function overlaps(a, b, slack) {
        return a.x + slack < b.x + b.width && b.x + slack < a.x + a.width
            && a.y + slack < b.y + b.height && b.y + slack < a.y + a.height
    }
    function collect(o, out) {
        if (!o || !o.visible || o.opacity === 0)
            return
        if (isText(o) && o.text !== "")
            out.push(o)
        for (var i = 0; i < o.children.length; ++i)
            collect(o.children[i], out)
    }
    function describe(t) {
        var path = []
        for (var p = t; p && path.length < 4; p = p.parent)
            path.push(p.objectName || (p.hasOwnProperty("kind") ? "part " + p.kind : String(p).split("(")[0]))
        return "'" + t.text.substring(0, 30) + "' [" + path.join(" < ") + "]"
    }

    /// Every text problem visible in this window right now.
    function textProblems(win) {
        var texts = []
        collect(rootOf(win), texts)
        var out = [], i, j
        for (i = 0; i < texts.length; ++i) {
            var t = texts[i], r = paintedRect(t), part = partOf(t)
            if (t.contentWidth > t.width + 1 || t.contentHeight > t.height + 1)
                out.push(describe(t) + " is larger than its own box")
            var box = boxOf(t)
            if (box) {
                var b = box.mapToItem(null, 0, 0, box.width, box.height)
                if (r.x < b.x - 0.5 || r.y < b.y - 0.5 || r.x + r.width > b.x + b.width + 0.5
                        || r.y + r.height > b.y + b.height + 0.5)
                    out.push(describe(t) + " sticks out of its " + (box.objectName || "container"))
            }
            for (j = i + 1; j < texts.length; ++j)
                // 2 px slack: line boxes include leading, so neighbouring lines may touch without the glyphs meeting
                if (boxOf(texts[j]) === box && overlaps(r, paintedRect(texts[j]), 2))
                    out.push(describe(t) + " overlaps " + describe(texts[j]))
            if (part)
                for (j = 0; j < part.pinRepeater.count; ++j) {
                    var pin = part.pinRepeater.itemAt(j)
                    if (pin && pin.visible && overlaps(r, pin.mapToItem(null, 0, 0, pin.width, pin.height), 0.5))
                        out.push(describe(t) + " overlaps pin " + pin.pinLabel)
                }
            var px = (t.font.pixelSize > 0 ? t.font.pixelSize : t.font.pointSize * 96 / 72) * scaleOf(t)
            if (minTextPx > 0 && !(part && part.preview) && px < minTextPx - 0.01)
                out.push(describe(t) + " is " + px.toFixed(1) + " px (minimum " + minTextPx + ")")
        }
        return out
    }

    /// The window's top item: holds the content and the popup overlay (popups are not under contentItem).
    function rootOf(win) {
        var r = win.contentItem
        while (r.parent)
            r = r.parent
        return r
    }

    /// True if a visible text in the window (popups included) contains @p part: proves a check saw it.
    function seesText(win, part) {
        var texts = []
        collect(rootOf(win), texts)
        return texts.some(function(t) { return t.text.indexOf(part) >= 0 })
    }

    function checkText(win, what) {
        settle(win)
        var problems = textProblems(win)
        verify(problems.length === 0, what + ":\n  " + problems.join("\n  "))
    }

    function test_textFresh() {
        checkText(sb, "fresh window")
    }

    function test_textAllSectionsAndParts() {
        var parts = buildScene()
        mouseClick(findChild(sb.contentItem, "header_complex"))
        checkText(sb, "every part, every palette section")
        var withSettings = ["INPUT", "busIn", "OUTPUT", "ADDER", "MUX", "SHIFTER", "REGISTER", "JKFF", "SPLITTER"]
        for (var i = 0; i < withSettings.length; ++i) {
            sb.select("gate", parts[withSettings[i]])
            checkText(sb, "settings of " + withSettings[i])
        }
        sb.select(null)
    }

    function test_textOverlays() {
        var parts = buildScene()
        sb.hoverPos = Qt.point(300, 300)
        sb.hoverTarget = { kind: "part", ref: parts.REGISTER }
        sb.hoverShown = true
        checkText(sb, "hover card")
        sb.hoverShown = false
        sb.showMessage("A long notice that has to wrap inside its box instead of running off the side of the canvas, "
                       + "however narrow the window is")
        sb.applySimState({}, {}, "123456", "oscillation")
        checkText(sb, "notice + status")
        sb.toggleHelp()
        tryVerify(function() { return sb.helpOpen }, 2000)
        verify(seesText(sb, "zoom around the cursor"), "the check reaches the help panel")
        checkText(sb, "help panel")
        sb.toggleHelp()
        var tile = findChild(sb.contentItem, "tile_half_adder")
        tile.menu.popup()
        tryVerify(function() { return tile.menu.opened }, 2000)
        verify(seesText(sb, "Edit"), "the check reaches the menu")
        checkText(sb, "custom tile menu")
        tile.menu.close()
        sb.requestDelete("a_rather_long_circuit_name")   // not placed, so it asks
        tryVerify(function() { return sb.confirmOpen }, 2000)
        verify(seesText(sb, "a_rather_long_circuit_name.json"), "the check reaches the dialog")
        checkText(sb, "confirm dialog")
        sb.answerConfirm(false)
    }

    function test_textEditor() {
        var ed = makeSandbox({ editorMode: true, editName: "", width: 1400, height: 1000 })
        checkText(ed, "editor window")
    }
}
