import QtQuick
import "surfaces.js" as Surfaces

/**
 * @file GateSymbol.qml
 * @brief Drawable: the symbol of a simple gate (AND ... BUF) as a solid piece of dark gray molded
 *        plastic in the gate's shape, standing on the steel board: its rim catches the light on the
 *        upper-left and is shaded on the lower-right, and it casts a soft shadow down-right. The
 *        inversion bubble and the XOR curve are part of the molding. The body sits @c lead pixels in
 *        from the pins: flat copper traces join them. The name is in white in the middle.
 *
 * Part symbol contract (GateSymbol / BoxSymbol / SwitchPanel / LampPanel, chosen in Theme.qml): the
 * Part loads it filling its own rectangle and passes itself as @c part; the symbol only draws and
 * reads the part's kind, spec, caption, lit and pinY(). Mouse handling and pins stay in the Part.
 */
Item
{
    id: symbol
    required property Item part

    readonly property string kind: part.kind
    readonly property bool single: kind === "NOT" || kind === "BUF"
    readonly property bool andish: kind === "AND" || kind === "NAND"
    readonly property bool bubble: kind === "NAND" || kind === "NOR" || kind === "XNOR" || kind === "NOT"
    readonly property bool xorish: kind === "XOR" || kind === "XNOR"
    readonly property real lead: 10             // copper trace, from a pin's edge to the body (parts.js: 110 wide)
    // the body: from x0 (its back) to x1 (its tip), full height; the pins are 6 px circles at the edges
    readonly property real x0: 6 + lead + (xorish ? 6 : 0)
    readonly property real x1: width - 6 - lead - (bubble ? 8 : 0)
    readonly property real d: x1 - x0
    readonly property real mid: height / 2
    readonly property real edge: 3              // the label keeps this far inside the body's edge

    onWidthChanged: art.requestPaint()
    onHeightChanged: art.requestPaint()
    onKindChanged: art.requestPaint()

    /// A point on a cubic Bezier at t.
    function cubic(p0, p1, p2, p3, t)
    {
        var u = 1 - t
        return u * u * u * p0 + 3 * u * u * t * p1 + 3 * u * t * t * p2 + t * t * t * p3
    }
    /// The t where a cubic's y (monotonic on [0, 1]) reaches @p y.
    function solve(y0, y1, y2, y3, y)
    {
        var lo = 0, hi = 1
        for (var i = 0; i < 40; ++i) {
            var t = (lo + hi) / 2
            if ((cubic(y0, y1, y2, y3, t) < y) === (y3 > y0)) lo = t; else hi = t
        }
        return (lo + hi) / 2
    }
    /// The body's back edge at height y (where the input leads end).
    function backAt(y)
    {
        if (andish || single)
            return x0
        var s = (y - 1) / (height - 2)                 // OR family: the curved back
        return (1 - s) * (1 - s) * x0 + 2 * (1 - s) * s * (x0 + d * 0.25) + s * s * x0
    }
    /// The body's front edge at height y.
    function frontAt(y)
    {
        var h = height
        if (single)
            return x0 + d * (1 - Math.abs(y - mid) / (mid - 1))
        if (andish) {
            var xm = x0 + d * 0.5, cx = xm + (x1 - xm) * 4 / 3
            return cubic(xm, cx, cx, xm, solve(1, 1, h - 1, h - 1, y))
        }
        var yq = y <= mid ? y : h - y                  // OR family: symmetric about the middle
        return cubic(x0, x0 + d * 0.5, x0 + d * 0.8, x1, solve(1, 1, h * 0.25, mid, yq))
    }

    Canvas
    {
        id: art
        readonly property real m: 8                   // room past the part for the shadow
        property var texture: null                    // the plastic's speckle (surfaces.js), made once
        property int textureTile: 0
        x: -m
        y: -m
        width: symbol.width + 2 * m
        height: symbol.height + 2 * m

        /// The body's outline, as a closed path.
        function body(ctx)
        {
            var h = symbol.height, x0 = symbol.x0, x1 = symbol.x1, d = symbol.d, mid = symbol.mid
            ctx.beginPath()
            ctx.moveTo(x0, 1)
            if (symbol.andish) {
                var xm = x0 + d * 0.5, cx = xm + (x1 - xm) * 4 / 3
                ctx.lineTo(xm, 1)
                ctx.bezierCurveTo(cx, 1, cx, h - 1, xm, h - 1)
                ctx.lineTo(x0, h - 1)
            } else if (symbol.single) {
                ctx.lineTo(x1, mid)
                ctx.lineTo(x0, h - 1)
            } else {
                ctx.bezierCurveTo(x0 + d * 0.5, 1, x0 + d * 0.8, h * 0.25, x1, mid)
                ctx.bezierCurveTo(x0 + d * 0.8, h * 0.75, x0 + d * 0.5, h - 1, x0, h - 1)
                ctx.quadraticCurveTo(x0 + d * 0.25, mid, x0, 1)
            }
            ctx.closePath()
        }
        /// The inversion bubble.
        function bubbleDisc(ctx)
        {
            ctx.beginPath()
            ctx.arc(symbol.x1 + 4, symbol.mid, 4, 0, 2 * Math.PI)
        }
        /// The XOR / XNOR curve behind the body.
        function xorCurve(ctx)
        {
            var h = symbol.height, x = symbol.x0 - 6
            ctx.beginPath()
            ctx.moveTo(x, 2)
            ctx.quadraticCurveTo(x + symbol.d * 0.25, symbol.mid, x, h - 2)
        }

        /// One molded piece: shadow, speckled plastic, lit and shaded rim, dark edge.
        function mold(ctx, shape)
        {
            ctx.save()
            ctx.shadowColor = Theme.partShadow
            ctx.shadowBlur = 4
            ctx.shadowOffsetX = 2
            ctx.shadowOffsetY = 3
            shape(ctx)
            ctx.fillStyle = Theme.gatePlastic
            ctx.fill()
            ctx.restore()

            shape(ctx)
            ctx.fillStyle = texture
            ctx.fill()

            // the rim: an outline shifted down-right shows inside along the upper-left edges (lit),
            // one shifted up-left along the lower-right edges (shaded)
            ctx.save()
            shape(ctx)
            ctx.clip()
            ctx.lineWidth = 3
            ctx.save(); ctx.translate(1.5, 1.5); shape(ctx); ctx.restore()
            ctx.strokeStyle = Surfaces.css(Theme.shine, 0.22)
            ctx.stroke()
            ctx.save(); ctx.translate(-1.5, -1.5); shape(ctx); ctx.restore()
            ctx.strokeStyle = Surfaces.css(Theme.shade, 0.4)
            ctx.stroke()
            ctx.restore()

            shape(ctx)
            ctx.lineWidth = 1
            ctx.strokeStyle = Theme.wireOutline
            ctx.stroke()
        }

        onPaint:
        {
            var ctx = getContext("2d")
            ctx.reset()
            var tile = Math.min(128, Math.floor(width), Math.floor(height))
            if (tile > textureTile) {
                texture = Surfaces.plasticPattern(ctx, tile, Theme.gatePlastic, Theme.shine, Theme.shade,
                                                  Theme.plasticGrainStrength, 2)
                textureTile = tile
            }
            ctx.translate(m, m)
            ctx.lineJoin = "round"
            ctx.lineCap = "round"
            var w = symbol.width, h = symbol.height, mid = symbol.mid

            // flat copper traces from the pins (under their edge) to the body (the XOR curve)
            var leads = []
            var ins = symbol.single ? [mid] : [h * 0.3, h * 0.7]
            for (var i = 0; i < ins.length; ++i)
                leads.push([3, ins[i], symbol.backAt(ins[i]) - (symbol.xorish ? 6 : 0) + 1, ins[i]])
            leads.push([symbol.x1 + (symbol.bubble ? 8 : 0) - 1, mid, w - 3, mid])
            ctx.lineCap = "butt"
            var passes = [[Theme.copperEdge, 5], [Theme.copper, 3]]
            for (var p = 0; p < passes.length; ++p) {
                ctx.strokeStyle = passes[p][0]
                ctx.lineWidth = passes[p][1]
                for (i = 0; i < leads.length; ++i) {
                    ctx.beginPath()
                    ctx.moveTo(leads[i][0], leads[i][1])
                    ctx.lineTo(leads[i][2], leads[i][3])
                    ctx.stroke()
                }
            }
            ctx.lineCap = "round"

            // the XOR curve: a molded rib, then the body, then the bubble
            if (symbol.xorish) {
                ctx.save()
                ctx.shadowColor = Theme.partShadow
                ctx.shadowBlur = 4
                ctx.shadowOffsetX = 2
                ctx.shadowOffsetY = 3
                xorCurve(ctx)
                ctx.strokeStyle = Theme.wireOutline
                ctx.lineWidth = 5
                ctx.stroke()
                ctx.restore()
                xorCurve(ctx)
                ctx.strokeStyle = Theme.gatePlastic
                ctx.lineWidth = 3
                ctx.stroke()
            }
            mold(ctx, body)
            if (symbol.bubble)
                mold(ctx, bubbleDisc)
        }
    }

    // the name, in white, centered in the body. It never shrinks below Theme.fontMin: the gate is made
    // big enough for it instead (parts.js).
    Text
    {
        id: nameLabel
        objectName: "nameLabel"
        // the body's inside at the name's height: what it must stay within
        readonly property real boxLeft: Math.max(symbol.backAt(symbol.mid - height / 2), symbol.backAt(symbol.mid))
                                        + symbol.edge
        readonly property real boxRight: Math.min(symbol.frontAt(symbol.mid - height / 2), symbol.frontAt(symbol.mid))
                                         - symbol.edge
        x: (boxLeft + boxRight - width) / 2
        y: Math.round(symbol.mid - height / 2)
        text: symbol.kind
        color: Theme.partInk
        font.pixelSize: Theme.fontTiny
        font.bold: true
    }
}
