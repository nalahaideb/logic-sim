.pragma library
/**
 * @file surfaces.js
 * @brief Repeating textures for canvases: brushed steel (the board) and molded plastic (the sidebar).
 *
 * Each tile is drawn once into the canvas's top-left corner, read back and cleared, and returned as a
 * pattern to fill with (ctx.fillStyle = pattern). The canvas must be at least as big as the tile (what
 * lies outside it reads back empty): callers ask for min(their size, the canvas's size) and make a new
 * tile when the canvas grows. (Building tiles pixel by pixel in JavaScript is far too slow.) The tiles
 * repeat without seams and come from a fixed seed, so they are the same every time. The start menu's
 * plastic is made the same way in C++ (faceplate.cpp).
 */

/// A seeded random number generator (0 <= r < 1): the same seed gives the same sequence.
function randomFrom(seed)
{
    var s = seed >>> 0
    return function() {
        s = (s * 1664525 + 1013904223) >>> 0
        return s / 4294967296
    }
}

/// A color (QML color) as a CSS color with opacity @p a.
function css(c, a)
{
    return "rgba(" + Math.round(c.r * 255) + "," + Math.round(c.g * 255) + "," + Math.round(c.b * 255) + "," + a + ")"
}

/// Reads the tile at the canvas's top-left back as a repeating pattern, and clears it.
function asPattern(ctx, size)
{
    var tile = ctx.getImageData(0, 0, size, size)
    ctx.clearRect(0, 0, size, size)
    return ctx.createPattern(tile, "repeat")
}

/**
 * @brief Brushed steel: @p base with fine horizontal brush marks, light and dark (opacity up to @p grain).
 * @return A pattern repeating every @p size pixels.
 */
function steelPattern(ctx, size, base, shine, grit, grain, seed)
{
    var random = randomFrom(seed)
    ctx.fillStyle = css(base, 1)
    ctx.fillRect(0, 0, size, size)
    for (var y = 0; y < size; ++y)
        for (var i = 0; i < 3; ++i) {
            var length = size * (0.15 + 0.6 * random()), x = random() * size - length / 2
            ctx.fillStyle = css(random() < 0.5 ? shine : grit, grain * random())
            for (var wrap = -size; wrap <= size; wrap += size)   // a mark running off one side comes back
                ctx.fillRect(x + wrap, y, length, 1)
        }
    return asPattern(ctx, size)
}

/**
 * @brief Molded matte plastic: @p base with fine specks, light and dark (opacity up to @p grain).
 * @return A pattern repeating every @p size pixels.
 */
function plasticPattern(ctx, size, base, shine, grit, grain, seed)
{
    var random = randomFrom(seed)
    ctx.fillStyle = css(base, 1)
    ctx.fillRect(0, 0, size, size)
    for (var k = size * size / 6; k > 0; --k) {
        var x = Math.floor(random() * size), y = Math.floor(random() * size)
        ctx.fillStyle = css(random() < 0.5 ? shine : grit, grain * random())
        ctx.fillRect(x, y, 1, 1)
    }
    return asPattern(ctx, size)
}
