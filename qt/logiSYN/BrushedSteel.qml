import QtQuick

/**
 * @file BrushedSteel.qml
 * @brief Drawable: brushed steel filling its parent: a satin gradient (lighter at the top) with fine
 *        horizontal brush marks. Put it first inside a steel panel's Rectangle; it keeps clear of the
 *        Rectangle's border and follows its rounded corners. The start menu's windows draw the same
 *        steel in C++ (faceplate.cpp).
 *
 * The marks come from a fixed seed, so every repaint (and every snapshot) is the same. It repaints only
 * when its size changes.
 */
Canvas
{
    property color light: Theme.metalLight
    property color dark: Theme.metalDark
    property real grain: Theme.steelGrainStrength  // opacity of the strongest brush mark
    property int marksPerRow: 3
    property int seed: 1

    readonly property real inset: parent && parent.border ? parent.border.width : 0
    readonly property real radius: parent && parent.radius !== undefined ? Math.max(0, parent.radius - inset) : 0

    anchors.fill: parent
    anchors.margins: inset
    onWidthChanged: requestPaint()
    onHeightChanged: requestPaint()

    onPaint:
    {
        var ctx = getContext("2d")
        ctx.reset()
        var w = width, h = height
        ctx.beginPath()
        ctx.roundedRect(0, 0, w, h, radius, radius)
        ctx.clip()
        var satin = ctx.createLinearGradient(0, 0, 0, h)
        satin.addColorStop(0, light)
        satin.addColorStop(1, dark)
        ctx.fillStyle = satin
        ctx.fillRect(0, 0, w, h)

        var s = seed >>> 0
        function random() { s = (s * 1664525 + 1013904223) >>> 0; return s / 4294967296 }
        var shine = Theme.shine, grit = Theme.shade
        for (var y = 0; y < h; ++y)
            for (var i = 0; i < marksPerRow; ++i) {
                var length = w * (0.15 + 0.6 * random()), x = random() * w - length / 2
                var c = random() < 0.5 ? shine : grit
                ctx.fillStyle = Qt.rgba(c.r, c.g, c.b, grain * random())
                ctx.fillRect(x, y, length, 1)
            }
    }
}
