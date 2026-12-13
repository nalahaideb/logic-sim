import QtQuick
import "surfaces.js" as Surfaces

/**
 * @file GridLayer.qml
 * @brief Drawable canvas layer: the board background: brushed steel (dark gunmetal outside the
 *        board), with a dot grid when zoomed in enough.
 *
 * Canvas layer contract (GridLayer / WireLayer, chosen in Theme.qml): the Sandbox loads
 * it filling the canvas area and passes itself as @c sandbox; the layer paints in board units
 * after sandbox.applyView(ctx) and is repainted with requestPaint() when the view or circuit changes.
 */
Canvas
{
    required property var sandbox

    property real dotSpacing: 20      // board units between grid dots
    property real dotSize: 1.5        // screen pixels
    property real minZoomForDots: 0.5
    property var steel: null          // the board's brushed steel (a repeating tile), made on the first paint
    property int steelTile: 0         // its size: 256, or the canvas's size if that is smaller (remade as it grows)

    onPaint:
    {
        var ctx = getContext("2d")
        ctx.reset()
        var tile = Math.min(256, Math.floor(width), Math.floor(height))
        if (tile > steelTile)
        {
            steel = Surfaces.steelPattern(ctx, tile, Theme.canvas, Theme.shine, Theme.shade,
                                          Theme.steelGrainStrength, 1)
            steelTile = tile
        }
        ctx.fillStyle = Theme.offBoard
        ctx.fillRect(0, 0, width, height)
        ctx.save()
        sandbox.applyView(ctx)
        ctx.fillStyle = steel       // in board units: the brush marks scale with the zoom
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
