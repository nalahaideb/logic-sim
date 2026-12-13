import QtQuick
import "geometry.js" as Geometry

/**
 * @file WireLayer.qml
 * @brief Drawable canvas layer: every wire (colored by sandbox.wireStyle(), with a dark outline and an
 *        arrowhead where it goes into an input pin), the handles on loose ends, junction dots and bus
 *        width labels. Above the background, below the parts.
 *        Follows the canvas layer contract in GridLayer.qml.
 *
 * Each wire draws its outline and then its color before the next wire, so where wires cross the later
 * one passes over the earlier one like a cable.
 */
Canvas
{
    required property var sandbox

    property real minLineWidth: 1.5   // screen pixels: wires never get thinner when zoomed out
    property real outline: Theme.wireOutlineWidth   // board units: the dark edge on each side
    property color outlineColor: Theme.wireOutline
    property var looseDash: [2, 1.5]  // dash, gap of a wire that isn't connected, in line widths
    property real handleRadius: 6     // board units: the dot on a loose end
    property real pinRadius: 6        // input pins are 12 px circles (Part.qml)
    property real arrowGap: 1         // between an arrowhead's tip and the pin's edge

    /// Arrowhead length and half-width for a wire this thick (board units).
    function arrowSize(thickness)
    {
        return { length: 5 + 1.2 * thickness, half: 2 + 0.9 * thickness }
    }

    /// True for an input pin (where a wire gets an arrowhead).
    function isInputPin(o)
    {
        return sandbox.isPin(o) && !o.isOutput
    }

    /**
     * @brief The arrowhead at one end of a route, pointing into the pin there, and the route cut back
     *        to its base (so the line stops where the arrow starts).
     * @return <tt>{ tip, base, dx, dy, half }</tt>, or null if the last stretch is too short for one.
     */
    function arrowAt(pts, atStart, thickness)
    {
        var e = atStart ? 0 : pts.length - 1, p = atStart ? 1 : pts.length - 2
        var dx = pts[e].x - pts[p].x, dy = pts[e].y - pts[p].y
        var len = Math.sqrt(dx * dx + dy * dy)
        var back = pinRadius + arrowGap
        var size = arrowSize(thickness)
        var length = Math.min(size.length, len - back - 1)
        if (len === 0 || length < 3)
            return null
        dx /= len
        dy /= len
        var tip = { x: pts[e].x - dx * back, y: pts[e].y - dy * back }
        var base = { x: tip.x - dx * length, y: tip.y - dy * length }
        pts[e] = base
        return { tip: tip, base: base, dx: dx, dy: dy, half: size.half }
    }

    function traceArrow(ctx, a)
    {
        ctx.beginPath()
        ctx.moveTo(a.tip.x, a.tip.y)
        ctx.lineTo(a.base.x - a.dy * a.half, a.base.y + a.dx * a.half)
        ctx.lineTo(a.base.x + a.dy * a.half, a.base.y - a.dx * a.half)
        ctx.closePath()
    }

    /// A filled dot with the dark outline round it.
    function dot(ctx, x, y, r, color)
    {
        ctx.fillStyle = outlineColor
        ctx.beginPath()
        ctx.arc(x, y, r + outline, 0, 2 * Math.PI)
        ctx.fill()
        ctx.fillStyle = color
        ctx.beginPath()
        ctx.arc(x, y, r, 0, 2 * Math.PI)
        ctx.fill()
    }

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
        var i, k
        for (i = 0; i < sandbox.wires.length; ++i)
        {
            var w = sandbox.wires[i]
            var st = sandbox.wireStyle(n, w.a || w.b, w.a !== null && w.b !== null)
            var core = Math.max(st.width, minLineWidth / sandbox.zoom)
            var casing = core + 2 * outline
            var route = sandbox.routeOf(w)
            var pts = route.slice()

            // arrowheads where it goes into an input pin; the line stops at their base
            var heads = []
            if (isInputPin(w.a))
                heads.push(arrowAt(pts, true, core))
            if (isInputPin(w.b))
                heads.push(arrowAt(pts, false, core))
            heads = heads.filter(function(a) { return a !== null })

            // outline: the line (dashes matched to the colored ones) and the arrowheads' edges
            ctx.strokeStyle = outlineColor
            ctx.lineWidth = casing
            ctx.setLineDash(st.dashed ? looseDash.map(function(v) { return v * core / casing }) : [])
            Geometry.strokeRoute(ctx, pts)
            ctx.setLineDash([])
            ctx.lineWidth = 2 * outline
            for (k = 0; k < heads.length; ++k)
            {
                traceArrow(ctx, heads[k])
                ctx.stroke()
            }

            // color
            ctx.strokeStyle = st.color
            ctx.lineWidth = core
            ctx.setLineDash(st.dashed ? looseDash : [])
            Geometry.strokeRoute(ctx, pts)
            ctx.setLineDash([])
            ctx.fillStyle = st.color
            for (k = 0; k < heads.length; ++k)
            {
                traceArrow(ctx, heads[k])
                ctx.fill()
            }

            // free ends get a handle: that is where the wire can be picked up again
            if (!w.a)
                dot(ctx, route[0].x, route[0].y, handleRadius, st.color)
            if (!w.b)
                dot(ctx, route[route.length - 1].x, route[route.length - 1].y, handleRadius, st.color)
            if (st.bits > 1)
                labels.push({ pts: route, style: st })
        }

        // junction dots, colored like their net
        for (i = 0; i < sandbox.junctions.length; ++i)
        {
            var j = sandbox.junctions[i]
            var js = sandbox.wireStyle(n, j, true)
            dot(ctx, j.x, j.y, 4 + js.width / 4, js.color)
        }

        // bus width labels on top of everything else
        for (i = 0; i < labels.length; ++i)
            sandbox.drawWidthLabel(ctx, labels[i].pts, labels[i].style)
        ctx.restore()
    }
}
