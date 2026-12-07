import QtQuick

/**
 * @file GridLayer.qml
 * @brief Drawable canvas layer: the board background (darker outside the board, dot grid when
 *        zoomed in enough).
 *
 * Canvas layer contract (GridLayer / NetGlow / WireLayer, chosen in Theme.qml): the Sandbox loads
 * it filling the canvas area and passes itself as @c sandbox; the layer paints in board units
 * after sandbox.applyView(ctx) and is repainted with requestPaint() when the view or circuit changes.
 */
Canvas
{
    required property var sandbox

    property real dotSpacing: 20      // board units between grid dots
    property real dotSize: 1.5        // screen pixels
    property real minZoomForDots: 0.5

    onPaint:
    {
        var ctx = getContext("2d")
        ctx.reset()
        ctx.fillStyle = Theme.offBoard
        ctx.fillRect(0, 0, width, height)
        ctx.save()
        sandbox.applyView(ctx)
        ctx.fillStyle = Theme.canvas
        ctx.fillRect(0, 0, sandbox.boardWidth, sandbox.boardHeight)
        if (sandbox.zoom >= minZoomForDots)
        {
            var step = dotSpacing
            var s = dotSize / sandbox.zoom
            var view = sandbox.scrollView
            var x0 = Math.max(0, Math.floor(view.contentX / sandbox.zoom / step) * step)
            var y0 = Math.max(0, Math.floor(view.contentY / sandbox.zoom / step) * step)
            var x1 = Math.min(sandbox.boardWidth, (view.contentX + width) / sandbox.zoom)
            var y1 = Math.min(sandbox.boardHeight, (view.contentY + height) / sandbox.zoom)
            ctx.fillStyle = Theme.gridDot
            for (var x = x0; x <= x1; x += step)
                for (var y = y0; y <= y1; y += step)
                    ctx.fillRect(x - s / 2, y - s / 2, s, s)
        }
        ctx.restore()
    }
}
