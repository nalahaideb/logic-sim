import QtQuick

/**
 * @file DigitSymbol.qml
 * @brief Drawable: the 8-segment display (DISPLAY): segments A..G and the decimal point DP behind a
 *        dark window in a plastic frame. Its one 8-bit input pin carries them least significant first:
 *        bit 0 = A ... bit 6 = G, bit 7 = DP (SegmentDisplay.h). A segment whose bit is 1 is lit, 0 is
 *        dark, and anything else (X, Z, "?", no value) shows in the unknown-wire color.
 *
 * Part symbol contract: see GateSymbol.qml.
 */
Item
{
    id: symbol
    objectName: "digitSymbol"
    required property Item part

    readonly property real lead: 10             // copper trace, from the pin's edge to the body
    /// Each segment's value ("0", "1", "X", "?" ...), A first; empty for a palette icon.
    property var values: []

    /// Re-reads the input pin's 8 bit nets (least significant, A, first). Called on new net values
    /// rather than bound, because nets() may rebuild the net cache, which a binding must not do.
    function refresh()
    {
        var pin = part.preview ? null : part.pinRepeater.itemAt(0)
        if (!pin)
            return
        var v = part.sandbox.netValues
        values = part.sandbox.nets().bitsOf(pin).map(function(b) { return v[b] })
        segments.requestPaint()
    }

    Connections
    {
        target: symbol.part.preview ? null : symbol.part.sandbox
        function onNetValuesChanged() { symbol.refresh() }
    }
    Component.onCompleted: refresh()

    /// Color of segment @p k (0 = A ... 7 = DP).
    function colorOf(k)
    {
        var b = values[k]
        return b === "1" ? Theme.lampOnMid : b === "0" || part.preview ? Theme.lampOffCore : Theme.wireUnknown
    }

    // copper trace from the pin to the body
    Rectangle
    {
        x: 6
        y: symbol.height / 2 - 2
        width: symbol.lead
        height: 4
        color: Theme.copper
        border.color: Theme.copperEdge
        border.width: 1
    }

    // the body: a dark window in a plastic frame
    Rectangle
    {
        id: body
        x: 6 + symbol.lead
        y: 4
        width: symbol.width - x - 4
        height: symbol.height - 8
        radius: 4
        color: Theme.lampOffEdge
        border.color: Theme.gatePlastic
        border.width: 3
    }

    Canvas
    {
        id: segments
        anchors.fill: body
        onWidthChanged: requestPaint()
        onHeightChanged: requestPaint()

        onPaint:
        {
            var ctx = getContext("2d")
            ctx.reset()
            var t = 6                                   // segment thickness
            var x0 = 8, y0 = 15                         // the digit's top-left corner
            var w = width - 2 * x0 - 12, h = height - 2 * y0, m = h / 2, gap = t * 0.7, slant = 0.12
            // a point of the digit, leaning right like a real display
            function px(x, y) { return x0 + x + slant * (h - y) }
            function segment(k, x1, y1, x2, y2)
            {
                ctx.strokeStyle = symbol.colorOf(k)
                ctx.beginPath()
                ctx.moveTo(px(x1, y1), y0 + y1)
                ctx.lineTo(px(x2, y2), y0 + y2)
                ctx.stroke()
            }
            ctx.lineWidth = t
            ctx.lineCap = "round"
            segment(0, gap, 0, w - gap, 0)              // A
            segment(1, w, gap, w, m - gap)              // B
            segment(2, w, m + gap, w, h - gap)          // C
            segment(3, gap, h, w - gap, h)              // D
            segment(4, 0, m + gap, 0, h - gap)          // E
            segment(5, 0, gap, 0, m - gap)              // F
            segment(6, gap, m, w - gap, m)              // G
            ctx.fillStyle = symbol.colorOf(7)           // DP
            ctx.beginPath()
            ctx.arc(px(w + 1.6 * t, h), y0 + h, t * 0.65, 0, 2 * Math.PI)
            ctx.fill()
        }
    }
}
