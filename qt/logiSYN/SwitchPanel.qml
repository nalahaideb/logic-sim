import QtQuick

/**
 * @file SwitchPanel.qml
 * @brief Drawable: the symbol of an INPUT. The metal plate of MetalPanel.qml with one toggle switch per
 *        bit, a straight metal lever coming out of a dark nut: up-right = 1, down-right = 0.
 *        Follows the part symbol contract in GateSymbol.qml.
 */
MetalPanel
{
    id: root

    property real lever: 13                        // lever length, from the switch's center
    property real leverWidth: 4                    // the same all along: a plain metal stick
    property real leverAngle: 45                   // degrees above (1) / below (0) horizontal
    property real nut: 13                          // diameter of the nut the lever comes out of
    property int flipMs: Theme.switchFlipMs

    // a switch; its origin is the bit's center (the lever's pivot)
    bit: Component
    {
        Item
        {
            readonly property bool isOn: Math.floor(root.part.value / Math.pow(2, index)) % 2 === 1
            x: modelData.x
            y: modelData.y

            Rectangle
            {
                x: -width / 2
                y: -height / 2
                width: root.nut
                height: root.nut
                radius: width / 2
                antialiasing: true
                border.color: Theme.metalEdge
                border.width: 1
                gradient: Gradient
                {
                    GradientStop { position: 0.0; color: Theme.nutLight }
                    GradientStop { position: 1.0; color: Theme.nutDark }
                }
            }

            // the lever: a straight chrome stick, pivoting in the nut
            Item
            {
                rotation: parent.isOn ? -root.leverAngle : root.leverAngle
                Behavior on rotation { NumberAnimation { duration: root.flipMs } }

                Rectangle
                {
                    y: -height / 2
                    width: root.lever
                    height: root.leverWidth
                    radius: 1
                    antialiasing: true
                    border.color: Theme.metalEdge
                    border.width: 1
                    gradient: Gradient
                    {
                        GradientStop { position: 0.0; color: Theme.chromeLight }
                        GradientStop { position: 1.0; color: Theme.chromeDark }
                    }
                }
            }
        }
    }
}
