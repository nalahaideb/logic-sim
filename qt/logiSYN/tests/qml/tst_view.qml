import QtQuick
import QtTest
import "Helpers.js" as H

// Zoom, panning, palette drops; the view never changes the circuit.
SandboxTestCase {
    name: "View"

    function test_zoomKeepsAnchorAndNetlist() {
        var d = H.place(sb, "DFF", 100, 100), a = H.place(sb, "AND", 300, 120)
        H.wireFrom(sb, H.pin(d, 2), H.pin(a, 0))
        var before = JSON.stringify(sb.getNetlist())
        var v = sb.boardView
        v.contentX = 50
        v.contentY = 30
        var wx = (v.contentX + 100) / sb.zoom, wy = (v.contentY + 100) / sb.zoom
        sb.setZoom(2, 100, 100)
        compare(sb.zoom, 2)
        verify(Math.abs((v.contentX + 100) / sb.zoom - wx) < 0.01 && Math.abs((v.contentY + 100) / sb.zoom - wy) < 0.01,
               "the point under the anchor stays put")
        compare(JSON.stringify(sb.getNetlist()), before, "netlist same at 200%")
        sb.setZoom(0.5)
        compare(JSON.stringify(sb.getNetlist()), before, "netlist same at 50%")
        var pp = H.pin(a, 1), vp = sb.board.mapToItem(sb.viewportItem, pp.cx, pp.cy)
        var back = sb.board.mapFromItem(sb.viewportItem, vp.x + 3, vp.y + 3)
        compare(sb.pinAt(back.x, back.y), pp, "a click at 50% lands on the right pin")
        compare(sb.tol(14), 28, "hit radius grows when zoomed out")
    }

    function test_zoomStepsClampAndFit() {
        sb.setZoom(0.5)
        sb.zoomStep(1)
        verify(Math.abs(sb.zoom - 0.67) < 0.001, "+ from 50% -> 67%")
        sb.zoomStep(-1); sb.zoomStep(-1)
        verify(Math.abs(sb.zoom - 0.33) < 0.001, "- twice -> 33%")
        sb.setZoom(10)
        compare(sb.zoom, sb.maxZoom, "clamped to the maximum")

        sb.setZoom(1)
        H.place(sb, "AND", 100, 100)
        H.place(sb, "OR", 700, 600)
        sb.zoomFit()
        verify(sb.zoom <= 1, "fit never zooms past 100%")
        for (var i = 0; i < sb.gates.length; ++i) {
            var g = sb.gates[i]
            var tl = sb.board.mapToItem(sb.viewportItem, g.x, g.y)
            var br = sb.board.mapToItem(sb.viewportItem, g.x + g.width, g.y + g.height)
            verify(tl.x >= 0 && tl.y >= 0 && br.x <= sb.viewportItem.width && br.y <= sb.viewportItem.height, g.kind + " in view")
        }
    }

    function test_paletteGhostDrop() {
        sb.setZoom(0.5)
        sb.boardView.contentX = 0
        sb.boardView.contentY = 0
        var target = sb.viewportItem.mapToItem(sb.contentItem, 300, 300)
        var ghost = sb.createPart("XOR", null, sb.contentItem, { z: 100, scale: sb.zoom })
        ghost.x = target.x - ghost.width / 2
        ghost.y = target.y - ghost.height / 2
        sb.dropGate(ghost)
        verify(sb.gates.indexOf(ghost) >= 0, "dropped")
        verify(Math.abs(ghost.x + ghost.width / 2 - 600) <= 10 && Math.abs(ghost.y + ghost.height / 2 - 600) <= 10,
               "lands under the cursor at 50%")
        compare(ghost.scale, 1, "placed at full size on the board")

        var g2 = sb.createPart("XOR", null, sb.contentItem, { z: 100 })
        g2.x = 5
        g2.y = 300
        var n = sb.gates.length
        sb.dropGate(g2)
        compare(sb.gates.length, n, "dropping on the palette cancels")
    }

    function test_clearAllResets() {
        H.place(sb, "AND", 100, 100)
        sb.setZoom(2)
        sb.boardView.contentX = 300
        sb.clearAll()
        verify(sb.zoom === 1 && sb.boardView.contentX === 0, "view reset")
        verify(sb.gates.length === 0 && sb.wires.length === 0 && sb.junctions.length === 0 && sb.graveyard.length === 0, "canvas empty")
    }
}
