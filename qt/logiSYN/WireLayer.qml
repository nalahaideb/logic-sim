import QtQuick
import "geometry.js" as Geometry

/**
 * @file WireLayer.qml
 * @brief Drawable canvas layer: every wire (coloured by sandbox.wireStyle()), the handles on loose
 *        ends, junction dots and bus width labels. Above the background, below the parts.
 *        Follows the canvas layer contract in GridLayer.qml.
 */
Canvas
{
    required property var sandbox

    property real minLineWidth: 1.5   // screen pixels: wires never get thinner when zoomed out
    property var looseDash: [2, 1.5]  // dash, gap of a wire that isn't connected, in line widths
    property real handleRadius: 6     // board units: the dot on a loose end

    onPaint:
    {
        var ctx = getContext("2d")
        ctx.reset()
        ctx.clearRect(0, 0, width, height)
        ctx.save()
        sandbox.applyView(ctx)
        ctx.lineCap = "round"
        ctx.lineJoin = "miter"
        var n = sandbox.nets()
        var labels = []
        var i
        for (i = 0; i < sandbox.wires.length; ++i)
        {
            var w = sandbox.wires[i]
            var st = sandbox.wireStyle(n, w.a || w.b, w.a !== null && w.b !== null)
            ctx.strokeStyle = st.color
            ctx.fillStyle = st.color
            ctx.lineWidth = Math.max(st.width, minLineWidth / sandbox.zoom)
            ctx.setLineDash(st.dashed ? looseDash : [])

            var pts = sandbox.routeOf(w)
            Geometry.strokeRoute(ctx, pts)
            ctx.setLineDash([])

            // free ends get a handle: that is where the wire can be picked up again
            var A = pts[0], B = pts[pts.length - 1]
            if (!w.a) { ctx.beginPath(); ctx.arc(A.x, A.y, handleRadius, 0, 2 * Math.PI); ctx.fill() }
            if (!w.b) { ctx.beginPath(); ctx.arc(B.x, B.y, handleRadius, 0, 2 * Math.PI); ctx.fill() }
            if (st.bits > 1)
                labels.push({ pts: pts, style: st })
        }

        // junction dots, coloured like their net
        for (i = 0; i < sandbox.junctions.length; ++i)
        {
            var j = sandbox.junctions[i]
            var js = sandbox.wireStyle(n, j, true)
            ctx.fillStyle = js.color
            ctx.beginPath()
            ctx.arc(j.x, j.y, 4 + js.width / 4, 0, 2 * Math.PI)
            ctx.fill()
        }

        // bus width labels on top of everything else
        for (i = 0; i < labels.length; ++i)
            sandbox.drawWidthLabel(ctx, labels[i].pts, labels[i].style)
        ctx.restore()
    }
}
