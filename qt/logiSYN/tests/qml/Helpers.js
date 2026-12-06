.pragma library
/**
 * @file Helpers.js
 * @brief Shared helpers for the Sandbox tests. @c sb is a Sandbox instance (see SandboxTestCase.qml).
 */

/**
 * @brief Creates a part and drops it on the board at (x, y), like a palette drag would.
 * @param params Settings; default: the kind's defaults.
 * @return The part (not placed if (x, y) is outside the visible canvas).
 */
function place(sb, kind, x, y, params) {
    var g = sb.createPart(kind, params, sb.board)
    g.x = x
    g.y = y
    sb.dropGate(g)
    return g
}

/// Pin @p i of part @p g (inputs first, then outputs, in the core's order).
function pin(g, i) {
    return g.pinRepeater.itemAt(i)
}

/**
 * @brief Draws a wire like the mouse would.
 * @param p Start: a pin, or <tt>{ x, y }</tt> on the board (empty canvas).
 * @param q End: a pin, or a board point.
 * @return The wire (the newest one).
 */
function wireFrom(sb, p, q) {
    var px = p.cx !== undefined ? p.cx : p.x, py = p.cy !== undefined ? p.cy : p.y
    var qx = q.cx !== undefined ? q.cx : q.x, qy = q.cy !== undefined ? q.cy : q.y
    if (p.cx !== undefined)
        sb.pressPin(p, px, py, true)
    else
        sb.pressCanvas(px, py, false)
    sb.dragWire((px + qx) / 2, (py + qy) / 2)
    sb.dragWire(qx, qy)
    sb.finishWire(qx, qy)
    return sb.wires[sb.wires.length - 1]
}

/// Drags from point @p at on a wire body to pin @p target: makes a junction and a branch.
function branch(sb, at, target) {
    sb.pressCanvas(at.x, at.y, false)
    sb.dragCanvas(at.x + 10, at.y + 10)
    sb.dragCanvas(target.cx, target.cy)
    sb.releaseCanvas(target.cx, target.cy)
}

/**
 * @brief A point in the middle of the first segment of @p route longer than @p minLength,
 *        away from the pins at both ends.
 * @param vertical Look at vertical segments instead of horizontal ones.
 * @return <tt>{ x, y }</tt>, or null if there is no such segment.
 */
function midOfSegment(route, minLength, vertical) {
    for (var k = 1; k < route.length; ++k) {
        var a = route[k - 1], b = route[k]
        var len = vertical ? Math.abs(b.y - a.y) : Math.abs(b.x - a.x)
        if (len > minLength)
            return { x: (a.x + b.x) / 2, y: (a.y + b.y) / 2 }
    }
    return null
}
