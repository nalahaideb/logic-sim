import QtQuick

/**
 * @file KeyButton.qml
 * @brief A push button of the Sandbox UI: behaviour only. Its look is the button face Theme.qml picks
 *        (buttonFace; contract: KeyCap.qml).
 *
 * Like a real key: it sinks while pressed and springs back on release (no hover effect). A latched
 * button stays down (the active mode, an open panel). Children declared on a button (a popup it owns)
 * are kept as its own.
 */
Item
{
    id: button

    property string text
    property bool latched: false        // stays down
    property bool dimmed: false         // looks unavailable; still takes clicks
    property int fontPx: Theme.fontKey  // legend size

    /// How far down the key is: 0 = up, 1 = fully pressed; a little below 0 on the rebound.
    property real level: 0
    readonly property bool down: mouse.pressed || latched

    signal clicked()

    implicitWidth: face.item ? face.item.implicitWidth : 0
    implicitHeight: face.item ? face.item.implicitHeight : 0

    Loader
    {
        id: face
        anchors.fill: parent
        Component.onCompleted: setSource(Theme.buttonFace, { button: button })
    }

    MouseArea
    {
        id: mouse
        anchors.fill: parent
        onClicked: button.clicked()
    }

    NumberAnimation
    {
        id: travel
        target: button
        property: "level"
    }

    onDownChanged:
    {
        travel.stop()
        travel.to = down ? 1 : 0
        travel.duration = down ? Theme.keyPressMs : Theme.keyReleaseMs
        travel.easing.type = down ? Easing.OutQuad : Easing.OutBack
        travel.start()
    }

    // a button that starts latched starts down, without animating
    Component.onCompleted:
    {
        travel.stop()
        level = down ? 1 : 0
    }
}
