import QtQuick
import QtTest
import "Helpers.js" as H

// The on-screen controls (palette, settings box, zoom bar, toolbar, notices), driven by
// mouse clicks / control signals like a user would. Items are found by objectName.
SandboxTestCase {
    name: "UI"
    when: windowShown

    SignalSpy { id: spy }

    function item(name, root) {
        var o = findChild(root || sb.contentItem, name)
        verify(o !== null, "found " + name)
        return o
    }

    function spyOn(target, signalName) {
        spy.clear()
        spy.target = target
        spy.signalName = signalName
        return spy
    }

    // the selector dial picks which group of parts the sidebar lists
    function test_gateDial() {
        var dial = item("gateDial")
        compare(sb.paletteCategory, "simple", "Simple by default")
        verify(item("tile_AND").visible && item("tile_INPUT").visible && item("tile_OUTPUT").visible,
               "the simple gates, with the I/O parts")
        verify(findChild(sb.contentItem, "tile_ADDER") === null, "no complex parts listed")
        mouseClick(item("dial_complex"))
        compare(sb.paletteCategory, "complex", "clicking a name turns the dial to it")
        tryCompare(dial, "pointer", dial.angleOf(1), 1000, "the knob points at it")
        tryVerify(function() { return findChild(sb.contentItem, "tile_ADDER") !== null }, 1000, "complex parts listed")
        verify(findChild(sb.contentItem, "tile_AND") === null, "and only them")
        verify(!item("newCircuitKey").visible, "+ new only with the custom circuits")
        mouseClick(item("dialKnob"))
        compare(sb.paletteCategory, "custom", "clicking the knob turns it to the next position")
        verify(item("newCircuitKey").visible)
        mouseClick(item("dialKnob"))
        compare(sb.paletteCategory, "simple", "and from the last back to the first")
    }

    // the scroll wheel stays in one place whichever group the dial shows (Custom's "+ new" and note
    // are inside the list, not above it)
    function test_scrollWheelStaysPut() {
        var wheel = item("scrollWheel")
        function at() { var r = wheel.mapToItem(null, 0, 0, wheel.width, wheel.height); return JSON.stringify([r.x, r.y, r.width, r.height]) }
        var home = at()
        var groups = ["complex", "custom", "simple"]
        for (var i = 0; i < groups.length; ++i) {
            sb.paletteCategory = groups[i]
            wait(50)
            compare(at(), home, "same place with " + groups[i])
        }
        var ed = makeSandbox({ editorMode: true, editName: "" })
        var edWheel = findChild(ed.contentItem, "scrollWheel")
        function edAt() { var r = edWheel.mapToItem(null, 0, 0, edWheel.width, edWheel.height); return JSON.stringify([r.x, r.y, r.width, r.height]) }
        var edHome = edAt()
        ed.paletteCategory = "custom"
        wait(50)
        compare(edAt(), edHome, "the editor's custom group (note, no + new) too")
    }

    // the scroll wheel turns with the list and scrolls it
    function test_scrollWheel() {
        var w = makeSandbox({ width: 1000, height: 520 })
        w.paletteCategory = "complex"
        var list = findChild(w.contentItem, "paletteList"), wheel = findChild(w.contentItem, "scrollWheel")
        verify(list !== null && wheel !== null)
        tryVerify(function() { return list.contentHeight > list.height }, 2000, "the complex parts overflow here")
        compare(wheel.turn, 0)
        mouseDrag(wheel, wheel.width / 2, wheel.height / 2 - 20, 0, 15)
        verify(list.contentY > 0, "dragging the wheel down scrolls the list down")
        verify(wheel.turn > 0, "and the wheel turned")
        wheel.scrollBy(10000)
        compare(list.contentY, list.contentHeight - list.height, "stops at the end")
        w.paletteCategory = "simple"
        compare(list.contentY, 0, "a new group starts at the top")
    }

    function test_paletteDragPlacesPart() {
        var tile = item("tile_NAND")
        var target = tile.mapFromItem(sb.viewportItem, 300, 300)
        mousePress(tile, tile.width / 2, tile.height / 2)
        mouseMove(tile, target.x, target.y, -1, Qt.LeftButton)
        mouseRelease(tile, target.x, target.y)
        compare(sb.gates.length, 1, "dropped on the canvas")
        compare(sb.gates[0].kind, "NAND")
        var c = sb.board.mapFromItem(sb.viewportItem, 300, 300)
        verify(Math.abs(sb.gates[0].x + sb.gates[0].width / 2 - c.x) <= 10, "under the cursor")
    }

    function test_customTileMenu() {
        sb.setCustomLibrary({ myx: { inputs: ["A"], outputs: ["Y"], deps: [] } }, "/tmp/circuits")
        sb.paletteCategory = "custom"
        tryVerify(function() { return findChild(sb.contentItem, "tile_myx") !== null }, 2000)
        var tile = item("tile_myx")
        verify(tile.visible, "custom tile shown")
        tryVerify(function() { return tile.width > 0 }, 2000, "new tile laid out")
        mouseClick(tile, tile.width / 2, tile.height / 2, Qt.RightButton)
        var menu = tile.menu
        tryVerify(function() { return menu.opened }, 2000, "right-click opens the menu")

        spyOn(sb, "edit_circuit")
        menu.itemAt(0).triggered()
        compare(spy.count, 1, "Edit... emits edit_circuit")
        compare(spy.signalArguments[0][0], "myx")

        spyOn(sb, "delete_circuit")
        menu.itemAt(1).triggered()
        verify(sb.confirmOpen, "Delete... asks first")
        sb.answerConfirm(true)
        compare(spy.count, 1, "confirmed -> delete_circuit")
        compare(spy.signalArguments[0][0], "myx")
    }

    function test_newCircuitButton() {
        spyOn(sb, "custom_circuit")
        mouseClick(item("tool_custom circuit"))
        compare(spy.count, 1, "toolbar button")
    }

    function test_submitAndClearButtons() {
        var a = H.place(sb, "INPUT", 20, 100), y = H.place(sb, "OUTPUT", 400, 100)
        H.wireFrom(sb, H.pin(a, 0), H.pin(y, 0))
        spyOn(sb, "user_submit")
        mouseClick(item("submitButton"))
        compare(spy.count, 1, "submit emits user_submit")
        var args = spy.signalArguments[0], nl = sb.getNetlist()
        compare(JSON.stringify(args[0]), JSON.stringify(nl.nets))
        compare(JSON.stringify(args[1]), JSON.stringify(nl.gates))
        compare(args[4], "instant")
        mouseClick(item("clearButton"))
        compare(sb.gates.length, 0, "clear empties the canvas")
    }

    function test_settingsBoxControls() {
        var box = item("settingsBox")
        verify(!box.visible, "hidden with nothing selected")
        var ad = H.place(sb, "ADDER", 300, 100)
        verify(box.visible, "shown for the selected adder")
        var spin = item("sizeSpin")
        spin.increase()
        spin.valueModified()
        compare(ad.spec.params.size, 2, "bits spin box")
        sb.undo()
        compare(ad.spec.params.size, 1, "one undo step")

        var sh = H.place(sb, "SHIFTER", 300, 400)
        item("opCombo").activated(2)
        compare(sh.spec.params.op, "SRA", "op combo box")

        var mux = H.place(sb, "MUX", 600, 100)
        item("widthSpin").increase(); item("widthSpin").valueModified()
        item("bitsSpin").increase(); item("bitsSpin").valueModified()
        verify(mux.spec.params.width === 3 && mux.spec.params.bits === 2, "mux spin boxes")

        var ff = H.place(sb, "JKFF", 600, 400)
        item("edgeCombo").activated(1)
        verify(ff.spec.params.falling, "edge combo box")
        mouseClick(item("setResetCheck"))
        verify(ff.spec.params.setReset && ff.inCount === 5, "SET/RESET check box")

        H.place(sb, "AND", 100, 600)
        verify(!box.visible, "no settings for a simple gate")
    }

    function test_zoomBar() {
        mouseClick(item("zoom_in"))
        compare(sb.zoom, 1.25, "+")
        mouseClick(item("zoom_out"))
        compare(sb.zoom, 1, "-")
        sb.setZoom(2)
        mouseClick(item("zoom_reset"))
        compare(sb.zoom, 1, "percentage resets to 100%")
        var slider = item("zoomSlider")
        slider.value = Math.log(2)
        slider.moved()
        verify(Math.abs(sb.zoom - 2) < 0.001, "slider (log scale)")
        sb.setZoom(1)
        H.place(sb, "AND", 100, 100)
        sb.boardView.contentX = 1200        // parts can only be dropped where the view shows the board
        sb.boardView.contentY = 1000
        H.place(sb, "AND", 1500, 1200)
        compare(sb.gates.length, 2)
        mouseClick(item("zoom_fit"))
        verify(sb.zoom < 1, "fit zooms out to show both parts")
        // the fader is vertical with its maximum at the top: dragging the cap up zooms in, down zooms out
        // (last: zooming scrolls the view)
        sb.setZoom(1)
        compare(slider.orientation, Qt.Vertical)
        var cap = slider.handle
        mouseDrag(cap, cap.width / 2, cap.height / 2, 0, -40)
        verify(sb.zoom > 1.2, "dragged up: zoomed in to " + sb.zoom)
        mouseDrag(cap, cap.width / 2, cap.height / 2, 0, 80)
        verify(sb.zoom < 0.8, "dragged down: zoomed out to " + sb.zoom)
    }

    function test_toolbarModes() {
        verify(!item("tool_next").visible, "next hidden in instant mode")
        mouseClick(item("tool_step"))
        compare(sb.evalMode, "step")
        verify(item("tool_next").visible, "next shown in step mode")
        wait(50)     // let the toolbar Row lay out the newly shown button
        spyOn(sb, "step_requested")
        mouseClick(item("tool_next"))
        compare(spy.count, 1, "next steps the simulation")
        mouseClick(item("tool_instant"))
        compare(sb.evalMode, "instant")
        H.place(sb, "AND", 100, 100)
        compare(sb.undoDepth, 1)
        mouseClick(item("tool_undo"))
        compare(sb.undoDepth, 0, "undo button")
        compare(sb.gates.length, 0)
    }

    // the status at the top: nothing during the live preview, the time and state of a submitted simulation
    function test_statusText() {
        var status = item("statusText")
        sb.applySimState({}, {}, "", "preview")
        verify(!status.visible, "no \"preview\" text while building")
        sb.applySimState({}, {}, "5", "idle")
        verify(status.visible && status.text === "t = 5  idle", status.text)
        sb.applySimState({}, {}, "42", "oscillation")
        verify(status.visible && status.text.indexOf("oscillation") > 0, "the oscillation warning still shows")
    }

    // buttons are keys: the active mode's key stays down
    function test_latchingKeys() {
        var instant = item("tool_instant"), step = item("tool_step")
        tryCompare(instant, "level", 1, 1000, "the active mode starts down")
        compare(step.level, 0)
        mouseClick(step)
        tryCompare(step, "level", 1, 1000, "step latches")
        tryCompare(instant, "level", 0, 1000, "instant springs back")
    }

    function test_messageNotice() {
        sb.showMessage("hello there")
        var t = item("messageText")
        compare(t.text, "hello there")
        verify(t.visible)
    }

    // every visual item under `root` (depth first)
    function allItems(root) {
        var out = [root]
        for (var i = 0; i < root.children.length; ++i)
            out = out.concat(allItems(root.children[i]))
        return out
    }

    function rectIn(itemA, ref) {
        var p = itemA.mapToItem(ref, 0, 0)
        return { x: p.x, y: p.y, w: itemA.width, h: itemA.height }
    }

    function test_toolbarCenteredClearOfScrollbar() {
        var vp = sb.viewportItem
        var tb = rectIn(item("toolbar"), vp)
        verify(Math.abs(tb.x + tb.w / 2 - vp.width / 2) <= 2, "toolbar centered (" + (tb.x + tb.w / 2) + " vs " + vp.width / 2 + ")")
        verify(tb.x + tb.w <= vp.width - 14, "toolbar clear of the vertical scrollbar")
        H.place(sb, "ADDER", 300, 300)      // selected -> settings box shows
        var box = rectIn(item("settingsBox"), vp)
        verify(item("settingsBox").visible)
        verify(box.y >= tb.y + tb.h || box.x + box.w <= tb.x, "settings box doesn't overlap the toolbar")
    }

    function test_editorToolbarAndPortField() {
        var ed = makeSandbox({ editorMode: true, editName: "" })
        verify(!findChild(ed.contentItem, "submitButton").visible, "no submit in the editor")
        verify(!findChild(ed.contentItem, "tool_step"), "no mode buttons in the editor")
        var a = H.place(ed, "INPUT", 20, 100), y = H.place(ed, "OUTPUT", 400, 100)
        H.wireFrom(ed, H.pin(a, 0), H.pin(y, 0))

        // port name field: select the INPUT, type, leave the field
        ed.select("gate", a)
        var pf = item("portField", ed.contentItem)
        verify(pf.visible, "port name field for INPUT in the editor")
        pf.text = "CIN"
        pf.textEdited()
        pf.editingFinished()
        compare(a.label, "CIN", "renamed through the field")

        var name = item("nameField", ed.contentItem)
        name.text = "wire_thru"
        compare(ed.circuitName, "wire_thru", "name field drives circuitName")
        compare(ed.editorHint, "", "ready")
        spyOn(ed, "editor_done")
        mouseClick(item("tool_Done", ed.contentItem))
        compare(spy.count, 1, "Done")
        compare(spy.signalArguments[0][0], "wire_thru")

        spyOn(ed, "editor_cancel")
        mouseClick(item("tool_Cancel", ed.contentItem))
        verify(ed.confirmOpen, "Cancel asks (there are changes)")
        ed.answerConfirm(false)
        compare(spy.count, 0, "No keeps the editor open")
    }
}
