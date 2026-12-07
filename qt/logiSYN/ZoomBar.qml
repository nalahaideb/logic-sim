import QtQuick
import QtQuick.Controls

/**
 * @file ZoomBar.qml
 * @brief Bottom-right zoom controls: - [slider] + [100%] [fit].
 */

Rectangle
{
    /// The Sandbox window this belongs to (all state and functions live there).
    required property var sandbox

    anchors.right: parent.right
    anchors.bottom: parent.bottom
    anchors.rightMargin: 18
    anchors.bottomMargin: 18
    z: 5
    width: zoomRow.width + 12
    height: 36
    radius: 4
    color: Theme.panel
    opacity: 0.95

    Row
    {
        id: zoomRow
        anchors.centerIn: parent
        spacing: 6

        Repeater
        {
            model: ["−"]
            delegate: zoomButton
        }

        Slider
        {
            id: zoomSlider
            objectName: "zoomSlider"
            anchors.verticalCenter: parent.verticalCenter
            width: 120
            // log scale: 100% sits in the middle-ish and both halves feel even
            from: Math.log(sandbox.minZoom)
            to: Math.log(sandbox.maxZoom)
            onMoved: sandbox.setZoom(Math.exp(value))
        }
        Binding
        {
            target: zoomSlider
            property: "value"
            value: Math.log(sandbox.zoom)
            when: !zoomSlider.pressed
        }

        Repeater
        {
            model: ["+", Math.round(sandbox.zoom * 100) + "%", "fit"]
            delegate: zoomButton
        }
    }

    Component
    {
        id: zoomButton

        Rectangle
        {
            objectName: modelData === "+" ? "zoom_in" : modelData === "−" ? "zoom_out"
                      : modelData === "fit" ? "zoom_fit" : "zoom_reset"
            anchors.verticalCenter: parent ? parent.verticalCenter : undefined
            width: modelData.length > 1 ? 46 : 26
            height: 26
            radius: 4
            color: zma.containsMouse ? Theme.controlHover : Theme.control

            Text
            {
                anchors.centerIn: parent
                text: modelData
                color: Theme.textStrong
                font.pixelSize: modelData.length > 1 ? Theme.fontBody : Theme.fontSymbol
            }

            MouseArea
            {
                id: zma
                anchors.fill: parent
                hoverEnabled: true
                onClicked:
                {
                    if (modelData === "+")
                        sandbox.zoomStep(1)
                    else if (modelData === "−")
                        sandbox.zoomStep(-1)
                    else if (modelData === "fit")
                        sandbox.zoomFit()
                    else
                        sandbox.setZoom(1)     // the percentage label resets to 100%
                }
            }
        }
    }
}
