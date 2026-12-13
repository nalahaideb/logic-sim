import QtQuick
import "geometry.js" as Geometry

/**
 * @file MetalPanel.qml
 * @brief What the INPUT and OUTPUT symbols are built on (SwitchPanel.qml, LampPanel.qml): a light steel
 *        plate with slanted sides like the buttons (KeyCap.qml), the part's caption engraved in a strip
 *        at the top, and one @c bit item per bit.
 *
 * Where each bit goes comes from the part's spec (parts.js bitPanel: @c cells): Part.qml uses the same
 * numbers to tell which switch a double-click hit. @c bit is created once per bit with @c index (the bit)
 * and @c modelData (its center, part coordinates). The plate's sides go in the room parts.js keeps on the
 * left and bottom. Everything about the plate's look is a parameter below, defaulting to the Theme.
 */
Item
{
    id: panel
    required property Item part
    property Component bit                         // what sits at each bit: a switch, a lamp

    property real thickness: Theme.panelThickness  // how far the plate stands out of the board
    property real sideAngle: Theme.keySideAngle    // the way its sides run (as the buttons')

    // from the plate to where it meets the board, in whole pixels (sharp edges)
    readonly property point toBoard: Qt.point(Math.round(Math.cos(sideAngle * Math.PI / 180) * thickness),
                                              Math.round(Math.sin(sideAngle * Math.PI / 180) * thickness))
    readonly property rect face: Qt.rect(Math.max(0, -toBoard.x), Math.max(0, -toBoard.y),
                                         width - Math.abs(toBoard.x), height - Math.abs(toBoard.y))

    // the plate's sides and outline
    Canvas
    {
        anchors.fill: parent
        property rect face: panel.face
        onFaceChanged: requestPaint()

        onPaint:
        {
            var ctx = getContext("2d")
            ctx.reset()
            var f = panel.face, t = panel.toBoard
            var fc = [Qt.point(f.x, f.y), Qt.point(f.x + f.width, f.y),
                      Qt.point(f.x + f.width, f.y + f.height), Qt.point(f.x, f.y + f.height)]
            var bc = fc.map(function(p) { return Qt.point(p.x + t.x, p.y + t.y) })
            var body = Geometry.convexHull(fc.concat(bc))
            ctx.fillStyle = Theme.metalBottom
            Geometry.tracePolygon(ctx, body)
            ctx.fill()
            var left = t.x <= 0
            ctx.fillStyle = Theme.metalSide
            Geometry.tracePolygon(ctx, left ? [fc[0], fc[3], bc[3], bc[0]] : [fc[1], fc[2], bc[2], bc[1]])
            ctx.fill()
            ctx.lineWidth = 1
            ctx.strokeStyle = Theme.metalEdge
            Geometry.tracePolygon(ctx, body)
            ctx.stroke()
        }
    }

    // the plate, with the caption engraved in the strip above the bits
    Rectangle
    {
        objectName: "panelPlate"
        x: panel.face.x
        y: panel.face.y
        width: panel.face.width
        height: panel.face.height
        border.color: Theme.metalEdge
        border.width: 1
        color: Theme.panel

        BrushedSteel {}

        Text
        {
            readonly property real strip: panel.part.spec.cells[0].y - panel.part.spec.cellSize.height / 2
            anchors.horizontalCenter: parent.horizontalCenter
            y: Math.round((strip - panel.face.y - height) / 2) + 1
            text: panel.part.caption
            color: Theme.metalInk
            style: Text.Raised
            styleColor: Theme.metalShine
            font.pixelSize: Theme.fontPanel
            font.bold: true
        }
    }

    Repeater
    {
        model: panel.part.spec.cells
        delegate: panel.bit
    }
}
