import QtQuick

/**
 * @file KeyCap.qml
 * @brief Drawable: a button face drawn as an ivory keycap seen from slightly above. The QML twin of
 *        keybutton.cpp (the start menu's keys); the steps below match its paintEvent.
 *
 * Button face contract (chosen in Theme.qml as buttonFace): KeyButton.qml loads it filling the button
 * and passes itself as @c button. The face draws @c button.text (size @c button.fontPx), sunk by
 * @c button.level (0 = up, 1 = down), faded while @c button.dimmed, and gives the button its size
 * through implicitWidth / implicitHeight. Everything about its look is a parameter below, defaulting
 * to the Theme.
 *
 * The top face is upright (edges parallel to the window); the sides run from it back to the panel in
 * the direction @c sideAngle. Pressing moves the face along that direction toward the panel.
 */
Item
{
    id: cap
    required property Item button

    property real sideAngle: Theme.keySideAngle   // degrees clockwise from "right"; 90 = straight down
    property real standing: Theme.keyHeight       // how far the key stands out of the panel at rest
    property real travel: Theme.keyTravel         // how far it sinks when pressed
    property real taper: Theme.keyTaper           // base larger than the face on every side
    property real socket: Theme.keySocket         // hole larger than the base on every side
    property real padX: 8                         // legend to the face's left / right edges
    property real padY: 3                         // legend to the face's top / bottom edges

    readonly property real rebound: 0.15          // most the key rises above rest on the spring-back (x travel)
    readonly property real margin: 2              // room for anti-aliasing and pixel snapping

    // from the face at rest to where it would meet the panel, in whole pixels (sharp edges at rest)
    readonly property point toPanel: Qt.point(Math.round(Math.cos(sideAngle * Math.PI / 180) * standing),
                                              Math.round(Math.sin(sideAngle * Math.PI / 180) * standing))
    readonly property point perPx: standing > 0 ? Qt.point(toPanel.x / standing, toPanel.y / standing)
                                                : Qt.point(0, 0)

    // how far the hole reaches past the face (at its highest) on each side
    readonly property real highest: standing + rebound * travel
    readonly property real reachLeft: Math.max(0, taper + socket - perPx.x * highest)
    readonly property real reachTop: Math.max(0, taper + socket - perPx.y * highest)
    readonly property real reachRight: Math.max(0, taper + socket + perPx.x * highest)
    readonly property real reachBottom: Math.max(0, taper + socket + perPx.y * highest)

    /// The face at rest: the room left after the reach, on whole pixels + 0.5 (sharp 1 px edges).
    readonly property rect rest: Qt.rect(Math.floor(margin + reachLeft + perPx.x * rebound * travel) + 0.5,
                                         Math.floor(margin + reachTop + perPx.y * rebound * travel) + 0.5,
                                         Math.floor(width - 2 * margin - reachLeft - reachRight),
                                         Math.floor(height - 2 * margin - reachTop - reachBottom))
    /// The face where it is now.
    readonly property rect face: faceAt(standing - travel * Math.max(-rebound, Math.min(1, button.level)))

    /// The face when it stands z above the panel.
    function faceAt(z) {
        return Qt.rect(rest.x + perPx.x * (standing - z), rest.y + perPx.y * (standing - z),
                       rest.width, rest.height)
    }

    implicitWidth: Math.ceil(legend.implicitWidth + 2 * padX + reachLeft + reachRight + 2 * margin) + 1
    implicitHeight: Math.ceil(legend.implicitHeight + 2 * padY + reachTop + reachBottom + 2 * margin) + 1
    opacity: button.dimmed ? Theme.keyDimmed : 1

    // convex hull of points (monotone chain)
    function hull(pts) {
        pts.sort(function(a, b) { return a.x - b.x || a.y - b.y })
        function turn(o, a, b) { return (a.x - o.x) * (b.y - o.y) - (a.y - o.y) * (b.x - o.x) }
        var h = []
        for (var i = 0; i < pts.length; ++i) {
            while (h.length >= 2 && turn(h[h.length - 2], h[h.length - 1], pts[i]) <= 0)
                h.pop()
            h.push(pts[i])
        }
        for (var j = pts.length - 2, lower = h.length + 1; j >= 0; --j) {
            while (h.length >= lower && turn(h[h.length - 2], h[h.length - 1], pts[j]) <= 0)
                h.pop()
            h.push(pts[j])
        }
        h.pop()
        return h
    }
    function corners(r) {
        return [Qt.point(r.x, r.y), Qt.point(r.x + r.width, r.y),
                Qt.point(r.x + r.width, r.y + r.height), Qt.point(r.x, r.y + r.height)]
    }

    // hole, sides, face, rims and outline (the face's own crease is the legend box's border)
    Canvas
    {
        anchors.fill: parent
        property rect face: cap.face
        onFaceChanged: requestPaint()

        function polygon(ctx, pts) {
            ctx.beginPath()
            ctx.moveTo(pts[0].x, pts[0].y)
            for (var i = 1; i < pts.length; ++i)
                ctx.lineTo(pts[i].x, pts[i].y)
            ctx.closePath()
        }

        onPaint:
        {
            var ctx = getContext("2d")
            ctx.reset()
            var f = cap.face, t = cap.taper, e = cap.socket, b0 = cap.faceAt(0)
            var b = Qt.rect(b0.x - t, b0.y - t, b0.width + 2 * t, b0.height + 2 * t)
            var fc = cap.corners(f), bc = cap.corners(b)     // top-left, top-right, bottom-right, bottom-left

            // 1. the hole in the panel the key sinks into
            ctx.fillStyle = Theme.keyHole
            ctx.fillRect(b.x - e, b.y - e, b.width + 2 * e, b.height + 2 * e)

            // 2. body: the silhouette in the bottom side's colour, then the left (or right) side over it
            var body = cap.hull(fc.concat(bc))
            ctx.fillStyle = Theme.keyBottom
            polygon(ctx, body)
            ctx.fill()
            var left = cap.toPanel.x <= 0
            ctx.fillStyle = Theme.keySide
            polygon(ctx, left ? [fc[0], fc[3], bc[3], bc[0]] : [fc[1], fc[2], bc[2], bc[1]])
            ctx.fill()

            // 3. top face, lit from the top-left
            var light = ctx.createLinearGradient(f.x, f.y, f.x + f.width, f.y + f.height)
            light.addColorStop(0, Theme.keyTopLight)
            light.addColorStop(1, Theme.keyTop)
            ctx.fillStyle = light
            ctx.fillRect(f.x, f.y, f.width, f.height)

            // 4. edges: light on the top-left rim, the front corner crease, the outline
            ctx.lineWidth = 1
            ctx.strokeStyle = Theme.keyRim
            ctx.beginPath()
            ctx.moveTo(f.x + 1, f.y + f.height - 1)
            ctx.lineTo(f.x + 1, f.y + 1)
            ctx.lineTo(f.x + f.width - 1, f.y + 1)
            ctx.stroke()
            ctx.strokeStyle = Theme.keyCrease
            ctx.beginPath()
            ctx.moveTo((left ? fc[3] : fc[2]).x, (left ? fc[3] : fc[2]).y)
            ctx.lineTo((left ? bc[3] : bc[2]).x, (left ? bc[3] : bc[2]).y)
            ctx.stroke()
            ctx.strokeStyle = Theme.keyEdge
            polygon(ctx, body)
            ctx.stroke()
        }
    }

    // the face's crease, holding the legend (the text checks keep the legend inside it)
    Rectangle
    {
        objectName: "keyFace"
        x: cap.face.x - 0.5
        y: cap.face.y - 0.5
        width: cap.face.width + 1
        height: cap.face.height + 1
        color: "transparent"
        border.color: Theme.keyCrease
        border.width: 1

        Text
        {
            id: legend
            x: Math.round((parent.width - width) / 2)
            y: Math.round((parent.height - height) / 2)
            text: cap.button.text.toUpperCase()
            color: Theme.keyLegend
            font.bold: true
            font.pixelSize: cap.button.fontPx
            font.letterSpacing: Theme.keyLetterSpacing
        }
    }
}
