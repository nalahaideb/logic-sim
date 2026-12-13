import QtQuick
import QtQuick.Controls

/**
 * @file SelectorDial.qml
 * @brief The sidebar's gate selector: a black plastic rotary knob, seen from slightly above like the keys
 *        (its side shows down-left), set into the plastic with its positions engraved around it: SIMPLE,
 *        COMPLEX, CUSTOM. Click a position's name to turn the knob to it and show that group of parts in
 *        the sidebar (sandbox.paletteCategory); click the knob to turn it to the next position.
 */
Item
{
    id: dial
    objectName: "gateDial"

    /// The Sandbox window this belongs to (all state and functions live there).
    required property var sandbox

    property var options: [{ id: "simple", label: "SIMPLE" }, { id: "complex", label: "COMPLEX" },
                           { id: "custom", label: "CUSTOM" }]
    property real spread: 60          // degrees between positions
    property real knobRadius: 21
    property real standing: 5         // how far the knob stands out of the plastic
    property real tickFrom: 27        // engraved tick marks, from / to this far from the center
    property real tickTo: 34
    property real labelGap: 4         // from the end of a tick to its name
    property int turnMs: Theme.dialTurnMs

    readonly property int position: Math.max(0, options.map(function(o) { return o.id }).indexOf(sandbox.paletteCategory))
    /// Degrees from straight up of position @p i.
    function angleOf(i) { return (i - (options.length - 1) / 2) * spread }
    /// Turns the knob to the next position (after the last: the first).
    function advance() { sandbox.paletteCategory = options[(position + 1) % options.length].id }

    // where the knob points; turns (animated) when the position changes
    property real pointer: angleOf(position)
    Behavior on pointer { NumberAnimation { id: turn; duration: dial.turnMs; easing.type: Easing.OutCubic } }
    readonly property bool turning: turn.running

    readonly property real cx: width / 2
    readonly property real cy: 60
    // from the knob's face to the plastic, in whole pixels (same direction as the keys' sides)
    readonly property point toPanel: Qt.point(Math.round(Math.cos(Theme.keySideAngle * Math.PI / 180) * standing),
                                              Math.round(Math.sin(Theme.keySideAngle * Math.PI / 180) * standing))
    implicitHeight: cy + knobRadius + standing + 8

    // the engraved ticks, the hole the knob sits in, and the knob
    Canvas
    {
        id: knob
        anchors.fill: parent
        property real pointer: dial.pointer
        onPointerChanged: requestPaint()
        onWidthChanged: requestPaint()

        function tone(c, a) { return Qt.rgba(c.r, c.g, c.b, a) }
        function disc(ctx, x, y, r) { ctx.beginPath(); ctx.arc(x, y, r, 0, 2 * Math.PI) }

        onPaint:
        {
            var ctx = getContext("2d")
            ctx.reset()
            var cx = dial.cx, cy = dial.cy, r = dial.knobRadius, t = dial.toPanel
            var bx = cx + t.x, by = cy + t.y                 // where the knob meets the plastic

            // ticks: cut into the plastic (dark, with a lit lower edge)
            ctx.lineCap = "round"
            for (var i = 0; i < dial.options.length; ++i) {
                var a = dial.angleOf(i) * Math.PI / 180, sx = Math.sin(a), sy = -Math.cos(a)
                ctx.lineWidth = 2
                ctx.strokeStyle = Theme.metalShine
                ctx.beginPath()
                ctx.moveTo(bx + sx * dial.tickFrom, by + sy * dial.tickFrom + 1)
                ctx.lineTo(bx + sx * dial.tickTo, by + sy * dial.tickTo + 1)
                ctx.stroke()
                ctx.strokeStyle = i === dial.position ? Theme.panelTextStrong : Theme.panelTextMuted
                ctx.beginPath()
                ctx.moveTo(bx + sx * dial.tickFrom, by + sy * dial.tickFrom)
                ctx.lineTo(bx + sx * dial.tickTo, by + sy * dial.tickTo)
                ctx.stroke()
            }

            // the hole in the plastic around the knob's foot
            ctx.fillStyle = tone(Theme.shade, 0.35)
            disc(ctx, bx, by, r + 2.5)
            ctx.fill()

            // the knob's side: the face stepped down to the plastic
            ctx.fillStyle = Theme.knobSide
            var steps = Math.max(Math.abs(t.x), Math.abs(t.y))
            for (var k = steps; k >= 0; --k) {
                disc(ctx, cx + t.x * k / steps, cy + t.y * k / steps, r)
                ctx.fill()
            }

            // the face: black plastic, lit from the top-left, with a fine rim
            var face = ctx.createRadialGradient(cx - r * 0.35, cy - r * 0.4, r * 0.1, cx, cy, r)
            face.addColorStop(0, Theme.knobTop)
            face.addColorStop(1, Theme.knobFace)
            ctx.fillStyle = face
            disc(ctx, cx, cy, r)
            ctx.fill()
            ctx.lineWidth = 1
            ctx.strokeStyle = tone(Theme.shine, 0.18)
            disc(ctx, cx, cy, r - 1.5)
            ctx.stroke()
            ctx.strokeStyle = Theme.wireOutline
            disc(ctx, cx, cy, r)
            ctx.stroke()

            // the pointer: an ivory line from near the middle to the edge
            var p = knob.pointer * Math.PI / 180, px = Math.sin(p), py = -Math.cos(p)
            ctx.lineWidth = 3
            ctx.strokeStyle = Theme.keyTop
            ctx.beginPath()
            ctx.moveTo(cx + px * r * 0.25, cy + py * r * 0.25)
            ctx.lineTo(cx + px * (r - 3), cy + py * (r - 3))
            ctx.stroke()
        }
    }

    // the positions' names: click one to turn the knob there
    Repeater
    {
        model: dial.options
        delegate: Text
        {
            // a name sits just beyond its tick: to the left of a tick on the left, to the right of one on
            // the right, above one at the top
            readonly property real angle: dial.angleOf(index) * Math.PI / 180
            readonly property real side: Math.abs(Math.sin(angle)) < 0.1 ? 0 : Math.sin(angle) > 0 ? 1 : -1
            readonly property real ax: dial.cx + dial.toPanel.x + Math.sin(angle) * (dial.tickTo + dial.labelGap)
            readonly property real ay: dial.cy + dial.toPanel.y - Math.cos(angle) * (dial.tickTo + dial.labelGap)
            objectName: "dial_" + modelData.id
            x: Math.round(side < 0 ? ax - width : side > 0 ? ax : ax - width / 2)
            y: Math.round(side === 0 ? ay - height : ay - height / 2)
            text: modelData.label
            color: index === dial.position ? Theme.panelTextStrong : Theme.panelTextMuted
            style: Text.Raised
            styleColor: Theme.metalShine
            font.pixelSize: Theme.fontSmall
            font.bold: true

            MouseArea
            {
                anchors.fill: parent
                anchors.margins: -4
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                onClicked: dial.sandbox.paletteCategory = modelData.id
                // custom circuits: where they are saved
                ToolTip.visible: modelData.id === "custom" && containsMouse && dial.sandbox.circuitsDir !== ""
                ToolTip.text: "Saved in " + dial.sandbox.circuitsDir
                ToolTip.delay: 600
            }
        }
    }

    // the knob itself: click to turn it to the next position
    MouseArea
    {
        objectName: "dialKnob"
        x: dial.cx - dial.knobRadius
        y: dial.cy - dial.knobRadius
        width: 2 * dial.knobRadius
        height: 2 * dial.knobRadius + dial.standing
        cursorShape: Qt.PointingHandCursor
        onClicked: dial.advance()
    }
}
