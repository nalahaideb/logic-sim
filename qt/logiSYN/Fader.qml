import QtQuick
import QtQuick.Controls

/**
 * @file Fader.qml
 * @brief A vertical slider drawn as a synth's audio-level fader: a black plastic cap with an ivory line
 *        across it, riding in a dark slot cut into the panel. Ruler notches are engraved beside the slot:
 *        long ones at the minimum, the middle and the maximum, medium ones at the quarters, short ones
 *        between.
 *
 * It is a Slider (QtQuick.Controls), so it behaves like one: drag the cap, click the slot to jump, mouse
 * wheel and keys. The maximum is at the top. Its look parameters are below, defaulting to the Theme.
 */
Slider
{
    id: fader
    orientation: Qt.Vertical

    property real capWidth: 30           // the cap's face
    property real capHeight: 16
    property real capDepth: 5            // how far the cap stands out of the panel
    property real sideAngle: Theme.keySideAngle   // its sides run this way from the face (as the keys')
    property real slotWidth: 4
    property int notches: 16             // spaces between the notches (a multiple of 4)
    property real notchGap: 3            // from the slot's edge to the notches
    property real notchLong: 9           // at the minimum, middle and maximum
    property real notchMedium: 6         // at the quarters
    property real notchShort: 3          // between

    // from the face to where the cap meets the panel, in whole pixels
    readonly property point toPanel: Qt.point(Math.round(Math.cos(sideAngle * Math.PI / 180) * capDepth),
                                              Math.round(Math.sin(sideAngle * Math.PI / 180) * capDepth))
    // where the cap's center line can be: the notches span this
    readonly property real travelTop: topPadding + capHeight / 2
    readonly property real travelBottom: topPadding + availableHeight - capHeight / 2

    implicitWidth: Math.max(capWidth - 2 * toPanel.x, slotWidth + 2 * (notchGap + notchLong)) + 4
    implicitHeight: 160
    topPadding: 2
    bottomPadding: 2 + toPanel.y          // room below for the cap's side at the bottom
    leftPadding: 0
    rightPadding: 0

    // the slot and the notches
    background: Canvas
    {
        x: 0
        y: 0
        width: fader.width
        height: fader.height
        onWidthChanged: requestPaint()
        onHeightChanged: requestPaint()

        onPaint:
        {
            var ctx = getContext("2d")
            ctx.reset()
            var cx = Math.round(fader.width / 2), top = fader.travelTop, bottom = fader.travelBottom
            // the slot: dark, with the light catching its lower-right wall
            var sw = fader.slotWidth, sx = cx - sw / 2, sy = top - 5, sh = bottom - top + 10
            ctx.beginPath()
            ctx.roundedRect(sx, sy, sw, sh, sw / 2, sw / 2)
            ctx.fillStyle = Theme.wheelSlot
            ctx.fill()
            ctx.beginPath()
            ctx.moveTo(sx + sw + 0.5, sy + 2)
            ctx.lineTo(sx + sw + 0.5, sy + sh - 1)
            ctx.lineTo(sx + 2, sy + sh + 0.5)
            ctx.strokeStyle = Theme.metalShine
            ctx.lineWidth = 1
            ctx.stroke()
            // the notches, engraved on both sides: a dark groove with light on its lower edge
            var n = fader.notches
            for (var i = 0; i <= n; ++i) {
                var len = i % (n / 2) === 0 ? fader.notchLong
                        : i % (n / 4) === 0 ? fader.notchMedium : fader.notchShort
                var y = Math.round(top + (bottom - top) * i / n) - 0.5
                var a = sw / 2 + fader.notchGap
                var passes = [[Theme.metalInk, 0], [Theme.metalShine, 1]]
                for (var p = 0; p < passes.length; ++p) {
                    ctx.beginPath()
                    ctx.moveTo(cx - a - len, y + passes[p][1])
                    ctx.lineTo(cx - a, y + passes[p][1])
                    ctx.moveTo(cx + a, y + passes[p][1])
                    ctx.lineTo(cx + a + len, y + passes[p][1])
                    ctx.strokeStyle = passes[p][0]
                    ctx.stroke()
                }
            }
        }
    }

    // the cap: this item is its face; the drawing reaches past it for the sides and the shadow
    handle: Item
    {
        x: Math.round((fader.width - width) / 2)
        y: Math.round(fader.topPadding + fader.visualPosition * (fader.availableHeight - height))
        width: fader.capWidth
        height: fader.capHeight

        Canvas
        {
            readonly property real m: 10
            x: -m
            y: -m
            width: parent.width + 2 * m
            height: parent.height + 2 * m

            onPaint:
            {
                var ctx = getContext("2d")
                ctx.reset()
                ctx.translate(m, m)
                var w = fader.capWidth, h = fader.capHeight, o = fader.toPanel
                // the whole cap down to the panel, casting its shadow down-right
                function hull() {
                    ctx.beginPath()
                    ctx.moveTo(0, 0); ctx.lineTo(w, 0); ctx.lineTo(w, h); ctx.lineTo(w + o.x, h + o.y)
                    ctx.lineTo(o.x, h + o.y); ctx.lineTo(o.x, o.y); ctx.closePath()
                }
                ctx.save()
                ctx.shadowColor = Theme.partShadow
                ctx.shadowBlur = 4
                ctx.shadowOffsetX = 2
                ctx.shadowOffsetY = 3
                hull()
                ctx.fillStyle = Theme.knobSide
                ctx.fill()
                ctx.restore()
                // the left side (facing the light a little) and the side below
                ctx.beginPath()
                ctx.moveTo(0, 0); ctx.lineTo(0, h); ctx.lineTo(o.x, h + o.y); ctx.lineTo(o.x, o.y); ctx.closePath()
                ctx.fillStyle = Theme.knobFace
                ctx.fill()
                // the face: lit from the top-left
                var g = ctx.createLinearGradient(0, 0, w, h)
                g.addColorStop(0, Theme.knobTop)
                g.addColorStop(1, Theme.knobFace)
                ctx.beginPath()
                ctx.roundedRect(0.5, 0.5, w - 1, h - 1, 2, 2)
                ctx.fillStyle = g
                ctx.fill()
                ctx.strokeStyle = Theme.wheelLight
                ctx.lineWidth = 1
                ctx.stroke()
                // grip grooves above and below the line
                var mid = h / 2
                var grooves = [-5, -3, 3, 5]
                for (var i = 0; i < grooves.length; ++i) {
                    var y = Math.round(mid + grooves[i]) - 0.5
                    ctx.beginPath(); ctx.moveTo(3, y); ctx.lineTo(w - 3, y)
                    ctx.strokeStyle = Theme.wheelDark; ctx.stroke()
                    ctx.beginPath(); ctx.moveTo(3, y + 1); ctx.lineTo(w - 3, y + 1)
                    ctx.strokeStyle = Theme.wheelLight; ctx.stroke()
                }
                // the line that reads against the notches
                ctx.beginPath()
                ctx.moveTo(2, mid)
                ctx.lineTo(w - 2, mid)
                ctx.strokeStyle = Theme.faderLine
                ctx.lineWidth = 2
                ctx.stroke()
            }
        }
    }
}
