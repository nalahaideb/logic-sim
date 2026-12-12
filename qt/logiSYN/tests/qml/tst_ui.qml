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

    function test_paletteSections() {
        verify(item("tile_AND").visible, "Simple gates open by default")
        verify(!item("tile_ADDER").visible, "Complex closed by default")
        mouseClick(item("header_complex"))
        verify(item("tile_ADDER").visible, "header click opens Complex")
        mouseClick(item("header_complex"))
        verify(!item("tile_ADDER").visible, "and closes it again")
        verify(item("tile_INPUT").visible && item("tile_OUTPUT").visible, "I/O always visible")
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

    // buttons are keys: the active mode's key and "?" while the help is open stay down
    function test_latchingKeys() {
        var instant = item("tool_instant"), step = item("tool_step"), help = item("helpButton")
        tryCompare(instant, "level", 1, 1000, "the active mode starts down")
        compare(step.level, 0)
        mouseClick(step)
        tryCompare(step, "level", 1, 1000, "step latches")
        tryCompare(instant, "level", 0, 1000, "instant springs back")
        mouseClick(help)
        tryCompare(help, "level", 1, 1000, "? stays down while the help is open")
        mouseClick(help)
        tryCompare(help, "level", 0, 1000, "and comes back up when it closes")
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

    function test_helpPanel() {
        var texts = allItems(sb.contentItem).filter(function(o) { return o.text !== undefined && String(o.text).indexOf("drag: wire") === 0 })
        compare(texts.length, 0, "the bottom cheat-sheet is gone")
        var help = item("helpButton")
        verify(!sb.helpOpen)
        mouseClick(help)
        tryVerify(function() { return sb.helpOpen }, 2000, "? opens the help")
        mouseClick(help)
        tryVerify(function() { return !sb.helpOpen }, 2000, "? again closes it")
        keyClick(Qt.Key_F1)
        tryVerify(function() { return sb.helpOpen }, 2000, "F1 opens it")
        keyClick(Qt.Key_Escape)
        tryVerify(function() { return !sb.helpOpen }, 2000, "Esc closes it")
        mouseClick(help)
        tryVerify(function() { return sb.helpOpen }, 2000)
        mouseClick(sb.contentItem, 60, 15)      // the sidebar's "Gates" heading: outside the (large) panel
        tryVerify(function() { return !sb.helpOpen }, 2000, "a click elsewhere closes it")
    }

    function test_toolbarCentredClearOfScrollbar() {
        var vp = sb.viewportItem
        var tb = rectIn(item("toolbar"), vp)
        verify(Math.abs(tb.x + tb.w / 2 - vp.width / 2) <= 2, "toolbar centred (" + (tb.x + tb.w / 2) + " vs " + vp.width / 2 + ")")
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
