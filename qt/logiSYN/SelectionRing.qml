import QtQuick
import QtQuick.Shapes

/**
 * @file SelectionRing.qml
 * @brief Drawable: the selection indicator of a part, a dashed rounded outline whose dashes march.
 *
 * Indicator contract (chosen in Theme.qml as partSelection): the Part loads it filling its own
 * rectangle and passes itself as @c part; the indicator shows while @c part.selected is true and
 * may draw outside the part (here: @c pad all round). Everything about its look and motion is a
 * parameter below, defaulting to the Theme, so it can be tuned or replaced without touching Part.
 */
Item
{
    id: root
    required property Item part

    property color color: Theme.highlight
    property real pad: 7                         // distance from the part's edge
    property real cornerRadius: 8
    property real strokeWidth: 2
    property var dashPattern: [3, 2]             // dash, gap: in stroke widths
    property int periodMs: Theme.selectionDashMs // time for one dash + gap to move by its length
    property bool animated: true                 // false: dashes stand still (at their start position)

    objectName: "partSelection"
    visible: part.selected
    onAnimatedChanged: if (!animated) ringPath.dashOffset = 0

    Shape
    {
        id: ring
        x: -root.pad
        y: -root.pad
        width: root.width + 2 * root.pad
        height: root.height + 2 * root.pad
        preferredRendererType: Shape.CurveRenderer

        ShapePath
        {
            id: ringPath
            objectName: "selectionPath"
            readonly property real r: root.cornerRadius
            strokeColor: root.color
            strokeWidth: root.strokeWidth
            fillColor: "transparent"
            strokeStyle: ShapePath.DashLine
            dashPattern: root.dashPattern
            startX: r; startY: 0
            PathLine { x: ring.width - ringPath.r; y: 0 }
            PathArc { x: ring.width; y: ringPath.r; radiusX: ringPath.r; radiusY: ringPath.r }
            PathLine { x: ring.width; y: ring.height - ringPath.r }
            PathArc { x: ring.width - ringPath.r; y: ring.height; radiusX: ringPath.r; radiusY: ringPath.r }
            PathLine { x: ringPath.r; y: ring.height }
            PathArc { x: 0; y: ring.height - ringPath.r; radiusX: ringPath.r; radiusY: ringPath.r }
            PathLine { x: 0; y: ringPath.r }
            PathArc { x: ringPath.r; y: 0; radiusX: ringPath.r; radiusY: ringPath.r }
        }

        // dashOffset is in stroke widths: one full dash + gap
        NumberAnimation
        {
            target: ringPath
            property: "dashOffset"
            from: root.dashPattern[0] + root.dashPattern[1]
            to: 0
            duration: root.periodMs
            loops: Animation.Infinite
            running: root.part.selected && root.animated
        }
    }
}
