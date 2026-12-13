import QtQuick
import "surfaces.js" as Surfaces

/**
 * @file MoldedPlastic.qml
 * @brief Drawable: matte molded plastic filling its parent (Theme.plastic with fine specks), for the
 *        faceplates that hold buttons (the sidebar) and the plastic windows (hover card, oscilloscope). Put it
 *        first inside the panel's Rectangle; it keeps clear of the Rectangle's border and follows its
 *        rounded corners. The start menu's windows use the same plastic, made in C++ (faceplate.cpp).
 *
 * With @c bevel > 0 the chosen edges are rounded over, as if the plastic stood higher than what is
 * around it: lit from the top-left, an edge brightens where it turns toward the light (top, left) and
 * darkens where it turns away (right, bottom). Pair it with PanelShadow.qml for the shadow it casts.
 */
Canvas
{
    property color base: Theme.plastic
    property real grain: Theme.plasticGrainStrength   // opacity of the strongest speck
    property int seed: 1

    property real bevel: 0                            // width of the rounded edge; 0: flat
    property bool bevelLeft: true
    property bool bevelTop: true
    property bool bevelRight: true
    property bool bevelBottom: true
    property real bevelStrength: 0.4                  // opacity of the light / shade at the very edge

    readonly property real inset: parent && parent.border ? parent.border.width : 0
    readonly property real radius: parent && parent.radius !== undefined ? Math.max(0, parent.radius - inset) : 0
    property var texture: null                        // the repeating tile, made on the first paint
    property int textureTile: 0                       // its size: 128, or the canvas's if smaller (remade as it grows)

    anchors.fill: parent
    anchors.margins: inset
    onWidthChanged: requestPaint()
    onHeightChanged: requestPaint()

    onPaint:
    {
        var ctx = getContext("2d")
        ctx.reset()
        var tile = Math.min(128, Math.floor(width), Math.floor(height))
        if (tile > textureTile)
        {
            texture = Surfaces.plasticPattern(ctx, tile, base, Theme.shine, Theme.shade, grain, seed)
            textureTile = tile
        }
        var w = width, h = height, b = bevel
        ctx.beginPath()
        ctx.roundedRect(0, 0, w, h, radius, radius)
        ctx.clip()
        ctx.fillStyle = texture
        ctx.fillRect(0, 0, w, h)
        if (b <= 0)
            return

        // one edge: a strip from the outer edge (x0, y0) inward to (x1, y1), strongest at the edge and
        // falling off fast (a curve, not a flat slope)
        function edge(x0, y0, x1, y1, tone, strength, rx, ry, rw, rh) {
            var g = ctx.createLinearGradient(x0, y0, x1, y1)
            g.addColorStop(0, Surfaces.css(tone, strength))
            g.addColorStop(0.35, Surfaces.css(tone, strength * 0.4))
            g.addColorStop(1, Surfaces.css(tone, 0))
            ctx.fillStyle = g
            ctx.fillRect(rx, ry, rw, rh)
        }
        var k = bevelStrength
        if (bevelTop)
            edge(0, 0, 0, b, Theme.shine, k, 0, 0, w, b)
        if (bevelLeft)
            edge(0, 0, b, 0, Theme.shine, k * 0.7, 0, 0, b, h)
        if (bevelRight)
            edge(w, 0, w - b, 0, Theme.shade, k, w - b, 0, b, h)
        if (bevelBottom)
            edge(0, h, 0, h - b, Theme.shade, k, 0, h - b, w, b)
    }
}
