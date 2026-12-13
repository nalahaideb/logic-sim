import QtQuick

/**
 * @file HoverCard.qml
 * @brief The hover info window: shown by the Sandbox after the mouse rests on a complex part
 *        (Sandbox.qml hoverInfo; wires and junctions get the Oscilloscope instead). Sits next to the
 *        cursor, inside the canvas, and never takes mouse input.
 */
Rectangle
{
    id: card
    objectName: "hoverCard"

    /// The Sandbox window this belongs to (all state and functions live there).
    required property var sandbox

    /// { title, lines } for the current target; a binding, so values update while it shows.
    readonly property var info: visible ? sandbox.hoverInfo(sandbox.hoverTarget) : ({ title: "", lines: [] })
    /// All of it as one string (tests, accessibility).
    readonly property string text: info.title + "\n" + info.lines.join("\n")

    visible: sandbox.hoverShown && sandbox.hoverTarget !== null && sandbox.hoverTarget.kind === "part"
    z: 20
    width: Math.min(360, column.implicitWidth + 20)
    height: column.implicitHeight + 14
    radius: 4
    color: Theme.plastic
    border.color: Theme.metalEdge

    PanelShadow { spread: 6 }
    MoldedPlastic { bevel: 4 }

    // 16 px right / below the cursor, flipped / clamped so it stays inside the canvas
    x: Math.max(4, sandbox.hoverPos.x + 16 + width > parent.width - 14 ? sandbox.hoverPos.x - 16 - width
                                                                        : sandbox.hoverPos.x + 16)
    y: Math.max(4, sandbox.hoverPos.y + 16 + height > parent.height - 14 ? sandbox.hoverPos.y - 16 - height
                                                                          : sandbox.hoverPos.y + 16)

    Column
    {
        id: column
        x: 10
        y: 7
        spacing: 3

        Text
        {
            text: card.info.title
            color: Theme.panelTextStrong
            font.bold: true
            font.pixelSize: Theme.fontTitle
        }
        Repeater
        {
            model: card.info.lines
            delegate: Text
            {
                width: Math.min(implicitWidth, 340)
                text: modelData
                color: Theme.panelText
                font.pixelSize: Theme.fontBody
                wrapMode: Text.Wrap
            }
        }
    }
}
