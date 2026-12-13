import QtQuick
import "surfaces.js" as Surfaces

/**
 * @file PanelShadow.qml
 * @brief Drawable: the soft shadow a raised panel casts on what is under it (light from the top-left,
 *        so it falls down and to the right). Put it inside the panel's Rectangle: it draws behind the
 *        panel (z -1) and reaches @c spread pixels beyond it; it never takes mouse input.
 */
Canvas
{
    property real spread: 8                  // how far the shadow reaches past the panel
    property real dx: 2                      // how far it is shifted right
    property real dy: 3                      //   and down
    property real strength: 0.3              // opacity right under the panel's edge

    readonly property real radius: parent && parent.radius !== undefined ? parent.radius : 0

    z: -1
    x: dx - spread
    y: dy - spread
    width: parent ? parent.width + 2 * spread : 0
    height: parent ? parent.height + 2 * spread : 0
    onWidthChanged: requestPaint()
    onHeightChanged: requestPaint()

    onPaint:
    {
        var ctx = getContext("2d")
        ctx.reset()
        // rounded rectangles from the widest (faintest) in: they add up to a soft edge
        var steps = Math.max(1, Math.round(spread))
        ctx.fillStyle = Surfaces.css(Theme.shade, strength / steps)
        for (var i = steps; i >= 0; --i) {
            var r = radius + i
            ctx.beginPath()
            ctx.roundedRect(spread - i, spread - i, width - 2 * (spread - i), height - 2 * (spread - i), r, r)
            ctx.fill()
        }
    }
}
