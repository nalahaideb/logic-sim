import QtQuick
import "geometry.js" as Geometry

/**
 * @file NetGlow.qml
 * @brief Drawable canvas layer: the selection indicator of a wire or junction, a pulsing glow
 *        under its whole net (below the wires so their colours stay readable).
 *        Follows the canvas layer contract in GridLayer.qml; shows while a wire / junction is selected.
 *        Its look and motion are the parameters below, defaulting to the Theme.
 */
Canvas
{
    id: glow
    required property var sandbox

    property color color: Theme.highlight
    property int periodMs: Theme.glowPulseMs   // half a pulse: fade in, then the same to fade out
    property real alpha: 0.25                  // opacity at rest ...
    property real alphaPulse: 0.4              // ... plus this much at the top of a pulse
    property real lineWidth: 9                 // board units, same pattern
    property real lineWidthPulse: 6
    property real dotRadius: 8                 // junctions
    property real dotRadiusPulse: 4
    property bool animated: true               // false: no pulse (stays at rest)

    property real pulse: 0
    readonly property bool active: sandbox.selected !== null && sandbox.selected.kind !== "gate"

    onPulseChanged: requestPaint()
    onAnimatedChanged: if (!animated) pulse = 0

    SequentialAnimation on pulse
    {
        running: glow.active && glow.animated
        loops: Animation.Infinite
        NumberAnimation { from: 0; to: 1; duration: glow.periodMs; easing.type: Easing.InOutSine }
        NumberAnimation { from: 1; to: 0; duration: glow.periodMs; easing.type: Easing.InOutSine }
    }

    onPaint:
    {
        var ctx = getContext("2d")
        ctx.reset()
        ctx.clearRect(0, 0, width, height)
        if (!active)
            return

        var n = sandbox.nets()
        var sel = sandbox.selected
        // the net is identified by any attached end of the selection
        var anchor = sel.kind === "junction" ? sel.ref : (sel.ref.a || sel.ref.b)
        var root = anchor ? n.root(anchor) : null

        ctx.save()
        sandbox.applyView(ctx)
        ctx.strokeStyle = color
        ctx.fillStyle = color
        ctx.globalAlpha = alpha + alphaPulse * pulse
        ctx.lineWidth = lineWidth + lineWidthPulse * pulse
        ctx.lineCap = "round"
        ctx.lineJoin = "round"

        var i, w
        for (i = 0; i < sandbox.wires.length; ++i)
        {
            w = sandbox.wires[i]
            var inNet = (w === sel.ref)
                     || (root !== null && ((w.a && n.root(w.a) === root) || (w.b && n.root(w.b) === root)))
            if (inNet)
                Geometry.strokeRoute(ctx, sandbox.routeOf(w))
        }
        for (i = 0; i < sandbox.junctions.length; ++i)
        {
            var j = sandbox.junctions[i]
            if (j === sel.ref || (root !== null && n.root(j) === root))
            {
                ctx.beginPath()
                ctx.arc(j.x, j.y, dotRadius + dotRadiusPulse * pulse, 0, 2 * Math.PI)
                ctx.fill()
            }
        }
        ctx.restore()
    }
}
