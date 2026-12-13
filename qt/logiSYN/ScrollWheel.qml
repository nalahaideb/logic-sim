import QtQuick

/**
 * @file ScrollWheel.qml
 * @brief The sidebar's scroll wheel: a black ribbed plastic thumbwheel turning in a slot in the plastic,
 *        beside the list of parts. It turns with the list (its ridges roll down as the list scrolls down),
 *        and turning it scrolls the list: drag it up or down, or use the mouse wheel over it. It is always
 *        there, whichever group of parts is shown.
 */
Item
{
    id: wheel
    objectName: "scrollWheel"

    /// The list it scrolls.
    required property Flickable flickable

    property real wheelHeight: 120   // the slot (the wheel shows through it), centered in this item
    property real radius: 40         // pixels the list scrolls per radian the wheel turns
    property int ridges: 28          // around the whole wheel
    property real dragSpeed: 2       // list pixels per pixel dragged

    /// How far the wheel has turned (radians): follows the list's scroll position.
    readonly property real turn: flickable.contentY / radius
    readonly property real maxScroll: Math.max(0, flickable.contentHeight - flickable.height)

    /// Scrolls the list by @p dy pixels (clamped to its ends).
    function scrollBy(dy) { flickable.contentY = Math.max(0, Math.min(maxScroll, flickable.contentY + dy)) }

    implicitWidth: 16
    onTurnChanged: face.requestPaint()

    Canvas
    {
        id: face
        x: 0
        y: Math.round((wheel.height - height) / 2)
        width: wheel.width
        height: Math.min(wheel.height, wheel.wheelHeight)
        onWidthChanged: requestPaint()
        onHeightChanged: requestPaint()

        function tone(c, a) { return Qt.rgba(c.r, c.g, c.b, a) }
        function mix(a, b, t) { return Qt.rgba(a.r + (b.r - a.r) * t, a.g + (b.g - a.g) * t, a.b + (b.b - a.b) * t, 1) }

        onPaint:
        {
            var ctx = getContext("2d")
            ctx.reset()
            var w = width, h = height, wall = 2

            // the slot: a dark opening whose walls slope down from the plastic (top / left shaded,
            // bottom / right lit, as the oscilloscope's screen)
            ctx.fillStyle = Theme.wheelSlot
            ctx.fillRect(0, 0, w, h)
            ctx.fillStyle = tone(Theme.shade, 0.35)
            ctx.fillRect(0, 0, w, wall)
            ctx.fillRect(0, 0, wall, h)
            ctx.fillStyle = tone(Theme.shine, 0.3)
            ctx.fillRect(0, h - wall, w, wall)
            ctx.fillRect(w - wall, 0, wall, h)

            // the wheel's rim through the slot: a cylinder seen side-on, brightest where it faces you
            var x0 = wall + 1, x1 = w - wall - 1, cy = h / 2, R = h / 2 - wall
            for (var y = wall; y < h - wall; ++y) {
                var s = Math.max(-1, Math.min(1, (y + 0.5 - cy) / R))
                ctx.fillStyle = mix(Theme.wheelDark, Theme.wheelLight, Math.sqrt(1 - s * s))
                ctx.fillRect(x0, y, x1 - x0, 1)
            }

            // the ridges, rolling with the turn: closer together toward the top and bottom
            var step = 2 * Math.PI / wheel.ridges
            for (var k = 0; k < wheel.ridges; ++k) {
                var phi = wheel.turn + k * step
                var facing = Math.cos(phi)
                if (facing < 0.1)
                    continue                                   // on the far side of the wheel
                var ry = cy + R * Math.sin(phi)
                ctx.fillStyle = tone(Theme.wheelDark, 0.9 * facing)
                ctx.fillRect(x0, ry - 1, x1 - x0, 1.5)
                ctx.fillStyle = tone(Theme.shine, 0.18 * facing)
                ctx.fillRect(x0, ry + 0.5, x1 - x0, 1)
            }
        }
    }

    // turning it: drag up / down, or the mouse wheel
    MouseArea
    {
        property real lastY: 0
        anchors.fill: face
        cursorShape: Qt.SizeVerCursor
        onPressed: (mouse) => { lastY = mouse.y }
        onPositionChanged: (mouse) =>
        {
            wheel.scrollBy((mouse.y - lastY) * wheel.dragSpeed)
            lastY = mouse.y
        }
        onWheel: (event) => wheel.scrollBy(-event.angleDelta.y / 2)
    }
}
