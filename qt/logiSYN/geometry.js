.pragma library
/**
 * @file geometry.js
 * @brief Pure geometry helpers (no state): wire routes for Sandbox.qml (board coordinates) and the
 *        outlines of drawn solids (KeyCap.qml, SwitchPanel.qml).
 */

/**
 * @brief Orthogonal route from end A to end B.
 *
 * Each directed end gets a short horizontal stub first. Output -> input to the right is
 * H-V-H through the middle; to the left (feedback) it loops above or below both parts.
 * Other combinations meet beyond the outermost stub, or use an L-shape.
 *
 * @param A            Start point <tt>{ x, y }</tt>.
 * @param da           Direction the wire leaves A: +1 right (output pin), -1 left (input pin),
 *                     0 any (junction / free end).
 * @param ga           The part A belongs to (to go around it), or null.
 * @param B            End point.
 * @param db           Direction the wire leaves B.
 * @param gb           The part B belongs to, or null.
 * @param outStub      Length of the stub out of an output pin.
 * @param inStub       Length of the stub into an input pin (longer: it holds the arrowhead).
 * @param detourMargin How far feedback loops pass outside the parts.
 * @return The corner points, A first and B last (run simplify() on it).
 */
function routePts(A, da, ga, B, db, gb, outStub, inStub, detourMargin)
{
    var M = detourMargin
    function stub(d) { return d === 1 ? outStub : inStub }
    var A1 = da ? { x: A.x + da * stub(da), y: A.y } : A
    var B1 = db ? { x: B.x + db * stub(db), y: B.y } : B
    var pts = [A]
    if (da)
        pts.push(A1)

    if (da && db)
    {
        if (da === 1 && db === -1)
        {
            if (B1.x >= A1.x)
            {
                // forward: horizontal - vertical - horizontal
                var mx = (A1.x + B1.x) / 2
                pts.push({ x: mx, y: A1.y }, { x: mx, y: B1.y })
            }
            else
            {
                // feedback (target is behind the source): loop above or below both gates
                var top = Math.min(ga.y, gb.y)
                var bot = Math.max(ga.y + ga.height, gb.y + gb.height)
                var dy = (A.y + B.y) / 2 >= (top + bot) / 2 ? bot + M : top - M
                pts.push({ x: A1.x, y: dy }, { x: B1.x, y: dy })
            }
        }
        else
        {
            // output -> output or input -> input: meet beyond the outermost stub
            var X = da === 1 ? Math.max(A1.x, B1.x) : Math.min(A1.x, B1.x)
            pts.push({ x: X, y: A1.y }, { x: X, y: B1.y })
        }
    }
    else if (da)
    {
        if ((B.x - A1.x) * da >= 0)
            pts.push({ x: B.x, y: A1.y })                   // L: across, then up / down
        else if (B.y > ga.y - M && B.y < ga.y + ga.height + M)
        {
            // the other end sits behind this gate: go around it
            var dy2 = B.y < ga.y + ga.height / 2 ? ga.y - M : ga.y + ga.height + M
            pts.push({ x: A1.x, y: dy2 }, { x: B.x, y: dy2 })
        }
        else
            pts.push({ x: A1.x, y: B.y })                   // L: up / down, then back
    }
    else
        pts.push({ x: B.x, y: A.y })

    if (db)
        pts.push(B1)
    pts.push(B)
    return pts
}

/// Drops repeated points and "corners" that are not corners (three points on one line).
function simplify(pts)
{
    var out = []
    for (var i = 0; i < pts.length; ++i)
    {
        var p = pts[i]
        if (out.length > 0)
        {
            var q = out[out.length - 1]
            if (Math.abs(p.x - q.x) < 0.5 && Math.abs(p.y - q.y) < 0.5)
                continue
        }
        if (out.length > 1)
        {
            var r = out[out.length - 2], s = out[out.length - 1]
            if ((Math.abs(r.x - s.x) < 0.5 && Math.abs(s.x - p.x) < 0.5)
                    || (Math.abs(r.y - s.y) < 0.5 && Math.abs(s.y - p.y) < 0.5))
                out.pop()
        }
        out.push(p)
    }
    return out
}

/// Strokes a polyline on a canvas context.
function strokeRoute(ctx, pts)
{
    ctx.beginPath()
    ctx.moveTo(pts[0].x, pts[0].y)
    for (var i = 1; i < pts.length; ++i)
        ctx.lineTo(pts[i].x, pts[i].y)
    ctx.stroke()
}

/**
 * @brief Closest point on segment p-q to (x, y).
 * @return <tt>{ x, y, d }</tt>: the point and its distance.
 */
function segClosest(p, q, x, y)
{
    var dx = q.x - p.x, dy = q.y - p.y
    var len = dx * dx + dy * dy
    var t = len > 0 ? ((x - p.x) * dx + (y - p.y) * dy) / len : 0
    t = Math.max(0, Math.min(1, t))
    var cx = p.x + t * dx, cy = p.y + t * dy
    return { x: cx, y: cy, d: Math.sqrt((cx - x) * (cx - x) + (cy - y) * (cy - y)) }
}

/**
 * @brief The point halfway along a route (by length).
 * @return <tt>{ x, y, horizontal }</tt>: the point and whether its segment is horizontal.
 */
function midpoint(pts)
{
    var total = 0, k
    for (k = 1; k < pts.length; ++k)
        total += Math.abs(pts[k].x - pts[k - 1].x) + Math.abs(pts[k].y - pts[k - 1].y)
    var half = total / 2
    for (k = 1; k < pts.length; ++k)
    {
        var len = Math.abs(pts[k].x - pts[k - 1].x) + Math.abs(pts[k].y - pts[k - 1].y)
        if (half <= len && len > 0)
        {
            var t = half / len
            return { x: pts[k - 1].x + (pts[k].x - pts[k - 1].x) * t,
                     y: pts[k - 1].y + (pts[k].y - pts[k - 1].y) * t,
                     horizontal: pts[k].y === pts[k - 1].y }
        }
        half -= len
    }
    return { x: pts[0].x, y: pts[0].y, horizontal: true }
}

/**
 * @brief Convex hull of points (monotone chain): the outline of a drawn solid (KeyCap, SwitchPanel).
 * @param pts Points <tt>{ x, y }</tt> (sorted in place).
 * @return The hull's corners, in order.
 */
function convexHull(pts)
{
    pts.sort(function(a, b) { return a.x - b.x || a.y - b.y })
    function turn(o, a, b) { return (a.x - o.x) * (b.y - o.y) - (a.y - o.y) * (b.x - o.x) }
    var h = []
    for (var i = 0; i < pts.length; ++i) {
        while (h.length >= 2 && turn(h[h.length - 2], h[h.length - 1], pts[i]) <= 0)
            h.pop()
        h.push(pts[i])
    }
    for (var j = pts.length - 2, lower = h.length + 1; j >= 0; --j) {
        while (h.length >= lower && turn(h[h.length - 2], h[h.length - 1], pts[j]) <= 0)
            h.pop()
        h.push(pts[j])
    }
    h.pop()
    return h
}

/// Traces a closed polygon on a canvas context (fill or stroke it afterwards).
function tracePolygon(ctx, pts)
{
    ctx.beginPath()
    ctx.moveTo(pts[0].x, pts[0].y)
    for (var i = 1; i < pts.length; ++i)
        ctx.lineTo(pts[i].x, pts[i].y)
    ctx.closePath()
}
