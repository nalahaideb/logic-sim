import QtQuick

/**
 * @file Oscilloscope.qml
 * @brief The wire inspector: an oscilloscope-style instrument docked in the canvas's bottom-left corner.
 *        Its screen stays dark until the mouse is on a fully connected wire or junction (one with a
 *        value, certain or unknown), then shows, in segment-display characters (SegmentDisplay.qml), the
 *        net's width, value, and the parts it goes to and comes from (Sandbox.qml scopeInfo):
 *
 *            BITS = 8
 *            VAL  = 128
 *            TO   = AND
 *            FROM = OR
 *
 * It goes dark again when the mouse leaves the wire, and stays dark while a submitted circuit is
 * evaluated. It never takes mouse input.
 */
Rectangle
{
    id: scope
    objectName: "oscilloscope"

    /// The Sandbox window this belongs to (all state and functions live there).
    required property var sandbox

    property int valueColumns: 12        // characters after "NAME = "; longer lists end in "+n"
    property real rim: 8                 // flat plastic between the housing's edge and the recess
    property real slope: 7               // width of the recess's sloped walls, down to the screen
    property real margin: 12             // screen edge to the characters
    readonly property real bezel: rim + slope

    /// The wire / junction being read, or null (dark screen).
    readonly property var info: sandbox.hoverShown && sandbox.hoverTarget !== null && sandbox.hoverTarget.kind !== "part"
                                ? sandbox.scopeInfo(sandbox.hoverTarget) : null

    /// Part names that fit in the value field, then "+n" for how many more there are.
    function fitNames(names)
    {
        var out = ""
        for (var i = 0; i < names.length; ++i) {
            var after = names.length - i - 1
            var more = after > 0 ? " +" + after : ""
            var next = out === "" ? names[i] : out + " " + names[i]
            if (next.length + more.length <= valueColumns) {
                out = next
                continue
            }
            if (out === "")    // not even the first fits: cut it short
                return names[i].substring(0, valueColumns - more.length) + more
            return out + " +" + (names.length - i)
        }
        return out
    }
    function field(s) { return s === "" ? "---" : s.substring(0, valueColumns) }

    /// What the screen says, line by line (also what the tests read).
    readonly property string text: !info ? ""
        : "BITS = " + info.bits + "\n"
          + "VAL  = " + field(info.value) + "\n"
          + "TO   = " + field(fitNames(info.to)) + "\n"
          + "FROM = " + field(fitNames(info.from))

    z: 20
    width: screen.width + 2 * bezel
    height: screen.height + 2 * bezel
    radius: 6
    color: Theme.plastic
    border.color: Theme.metalEdge

    // bottom left, as far from the edges as the zoom bar (bottom right)
    anchors.left: parent.left
    anchors.bottom: parent.bottom
    anchors.leftMargin: 18
    anchors.bottomMargin: 18

    PanelShadow { spread: 6 }
    MoldedPlastic { bevel: 4 }

    // the recess: four sloped plastic walls from the front of the housing down to the screen, mitered
    // at the corners. Lit from the top-left: the top and left walls face away from the light (shaded,
    // darkest down at the glass), the bottom and right walls face it (lit).
    Canvas
    {
        x: scope.rim
        y: scope.rim
        width: screen.width + 2 * scope.slope
        height: screen.height + 2 * scope.slope
        onWidthChanged: requestPaint()
        onHeightChanged: requestPaint()

        onPaint:
        {
            var ctx = getContext("2d")
            ctx.reset()
            var w = width, h = height, s = scope.slope
            function tone(c, a) { return Qt.rgba(c.r, c.g, c.b, a) }
            // one wall: polygon pts, shaded from its outer edge (o0 -> o1 direction) to the glass
            function wall(pts, x0, y0, x1, y1, c, outer, inner) {
                var g = ctx.createLinearGradient(x0, y0, x1, y1)
                g.addColorStop(0, tone(c, outer))
                g.addColorStop(1, tone(c, inner))
                ctx.fillStyle = g
                ctx.beginPath()
                ctx.moveTo(pts[0], pts[1])
                for (var i = 2; i < pts.length; i += 2)
                    ctx.lineTo(pts[i], pts[i + 1])
                ctx.closePath()
                ctx.fill()
            }
            wall([0, 0, w, 0, w - s, s, s, s], 0, 0, 0, s, Theme.shade, 0.12, 0.38)              // top
            wall([0, 0, s, s, s, h - s, 0, h], 0, 0, s, 0, Theme.shade, 0.06, 0.24)              // left
            wall([0, h, s, h - s, w - s, h - s, w, h], 0, h, 0, h - s, Theme.shine, 0.35, 0.12)  // bottom
            wall([w, 0, w, h, w - s, h - s, w - s, s], w, 0, w - s, 0, Theme.shine, 0.22, 0.06)  // right

            // the edge where the front turns down into the recess, and the miters at the corners
            ctx.lineWidth = 1
            ctx.strokeStyle = tone(Theme.shade, 0.22)
            ctx.strokeRect(0.5, 0.5, w - 1, h - 1)
            ctx.strokeStyle = tone(Theme.shade, 0.10)
            ctx.beginPath()
            ctx.moveTo(0.5, 0.5); ctx.lineTo(s, s)
            ctx.moveTo(w - 0.5, 0.5); ctx.lineTo(w - s, s)
            ctx.moveTo(0.5, h - 0.5); ctx.lineTo(s, h - s)
            ctx.moveTo(w - 0.5, h - 0.5); ctx.lineTo(w - s, h - s)
            ctx.stroke()
        }
    }

    // the screen: dark green glass at the bottom of the recess, with a faint graticule
    Rectangle
    {
        id: screen
        x: scope.bezel
        y: scope.bezel
        // sized for the longest readout, so it keeps its size when dark
        width: sizer.implicitWidth + 2 * scope.margin
        height: sizer.implicitHeight + 2 * scope.margin
        radius: 2
        color: Theme.scopeScreen
        border.color: Theme.wireOutline     // where the glass meets the plastic
        border.width: 1

        Canvas
        {
            anchors.fill: parent
            anchors.margins: parent.border.width
            onWidthChanged: requestPaint()
            onHeightChanged: requestPaint()
            onPaint:
            {
                var ctx = getContext("2d")
                ctx.reset()
                ctx.strokeStyle = Theme.scopeGrid
                ctx.lineWidth = 1
                var step = 16
                for (var x = step; x < width; x += step) {
                    ctx.beginPath(); ctx.moveTo(Math.round(x) + 0.5, 0); ctx.lineTo(Math.round(x) + 0.5, height); ctx.stroke()
                }
                for (var y = step; y < height; y += step) {
                    ctx.beginPath(); ctx.moveTo(0, Math.round(y) + 0.5); ctx.lineTo(width, Math.round(y) + 0.5); ctx.stroke()
                }

                // the recess's walls shade the top and left of the glass; a faint sheen across it
                function tone(c, a) { return Qt.rgba(c.r, c.g, c.b, a) }
                var top = ctx.createLinearGradient(0, 0, 0, 8)
                top.addColorStop(0, tone(Theme.shade, 0.55))
                top.addColorStop(1, tone(Theme.shade, 0))
                ctx.fillStyle = top
                ctx.fillRect(0, 0, width, 8)
                var left = ctx.createLinearGradient(0, 0, 5, 0)
                left.addColorStop(0, tone(Theme.shade, 0.4))
                left.addColorStop(1, tone(Theme.shade, 0))
                ctx.fillStyle = left
                ctx.fillRect(0, 0, 5, height)
                var sheen = ctx.createLinearGradient(0, 0, width * 0.6, height)
                sheen.addColorStop(0, tone(Theme.shine, 0.07))
                sheen.addColorStop(0.5, tone(Theme.shine, 0.02))
                sheen.addColorStop(1, tone(Theme.shine, 0))
                ctx.fillStyle = sheen
                ctx.fillRect(0, 0, width, height)
            }
        }

        SegmentDisplay
        {
            id: sizer
            visible: false
            text: "FROM = " + "8".repeat(scope.valueColumns) + "\n\n\n"     // 4 lines, the widest one
        }

        SegmentDisplay
        {
            id: readout
            objectName: "scopeReadout"
            x: scope.margin
            y: scope.margin
            width: implicitWidth
            height: implicitHeight
            text: scope.text
        }
    }
}
