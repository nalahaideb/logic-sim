import QtQuick

/**
 * @file LampPanel.qml
 * @brief Drawable: the symbol of an OUTPUT. The metal plate of MetalPanel.qml with one lamp per bit: a
 *        smooth, rounded red glass dome set into a hole in the plate. 1 lights it (and its light spills
 *        onto the plate around it), 0 leaves it dark, an unknown bit (X, Z, not simulated yet) glows dimly.
 *        Follows the part symbol contract in GateSymbol.qml.
 */
MetalPanel
{
    id: root

    property real glass: 16    // diameter of the glass dome
    property real recess: 2    // width of the hole's wall showing around the glass
    property real glow: 15     // radius of the light spilling onto the plate

    /// Bit @p k's level: "0", "1", or anything else for unknown. part.level is one character for a 1-bit
    /// OUTPUT, the bits most significant first for a bus, or "?" before the first simulation.
    function bitLevel(k)
    {
        var s = part.level, w = part.bits
        return s.length === w ? s.charAt(w - 1 - k) : "?"
    }

    // a lamp, centered on the bit's center
    bit: Component
    {
        Canvas
        {
            /// "on", "off" or "dim" (unknown); palette icons stay dark.
            readonly property string lit: root.part.preview ? "off"
                                        : ({ "1": "on", "0": "off" })[root.bitLevel(index)] || "dim"
            objectName: "lamp" + index
            width: 2 * root.glow
            height: width
            x: modelData.x - width / 2
            y: modelData.y - height / 2
            onLitChanged: requestPaint()

            onPaint:
            {
                var ctx = getContext("2d")
                ctx.reset()
                var c = width / 2, r = root.glass / 2, hole = r + root.recess
                function disc(radius) { ctx.beginPath(); ctx.arc(c, c, radius, 0, 2 * Math.PI) }
                function clear(col) { return Qt.rgba(col.r, col.g, col.b, 0) }

                // 1. light spilling onto the plate around a lit (or unknown) lamp
                if (lit !== "off") {
                    var spill = lit === "on" ? Theme.lampGlow : Theme.lampGlowDim
                    var halo = ctx.createRadialGradient(c, c, r, c, c, c)
                    halo.addColorStop(0, spill)
                    halo.addColorStop(1, clear(spill))
                    ctx.fillStyle = halo
                    disc(c)
                    ctx.fill()
                }

                // 2. the hole: lit from the top-left, so its upper-left wall is in shadow
                var wall = ctx.createLinearGradient(c - hole, c - hole, c + hole, c + hole)
                wall.addColorStop(0, Theme.recessShadow)
                wall.addColorStop(1, Theme.recessLight)
                ctx.fillStyle = wall
                disc(hole)
                ctx.fill()

                // 3. the glass dome, brightest a little up-left of its center
                var dome = ctx.createRadialGradient(c - 0.3 * r, c - 0.3 * r, 0, c, c, r)
                if (lit === "on") {
                    dome.addColorStop(0, Theme.lampOnCore)
                    dome.addColorStop(0.45, Theme.lampOnMid)
                    dome.addColorStop(1, Theme.lampOnEdge)
                } else {
                    dome.addColorStop(0, lit === "dim" ? Theme.lampDimCore : Theme.lampOffCore)
                    dome.addColorStop(1, lit === "dim" ? Theme.lampDimEdge : Theme.lampOffEdge)
                }
                ctx.fillStyle = dome
                disc(r)
                ctx.fill()
                ctx.lineWidth = 1
                ctx.strokeStyle = Theme.metalEdge
                ctx.stroke()

                // 4. the shine of the glass: a soft reflection up-left
                var sx = c - 0.38 * r, sy = c - 0.42 * r
                var shine = ctx.createRadialGradient(sx, sy, 0, sx, sy, 0.45 * r)
                shine.addColorStop(0, Theme.lampShine)
                shine.addColorStop(1, clear(Theme.lampShine))
                ctx.fillStyle = shine
                disc(r)
                ctx.fill()
            }
        }
    }
}
