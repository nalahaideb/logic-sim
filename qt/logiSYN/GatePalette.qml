import QtQuick
import QtQuick.Controls
import QtQuick.Layouts

/**
 * @file GatePalette.qml
 * @brief The sidebar: the gate selector dial (SIMPLE with the I/O parts, COMPLEX, CUSTOM), the list of
 *        draggable tiles of the chosen group with its scroll wheel, the Custom tile menu
 *        (Edit... / Delete...), and the submit / clear buttons.
 */

Rectangle
{
    id: sidebar
    /// The Sandbox window this belongs to (all state and functions live there).
    required property var sandbox

    Layout.preferredWidth: 210
    Layout.fillHeight: true
    color: Theme.plastic
    z: 10 //draw above the canvas so dragged tiles aren't hidden

    // the plastic stands higher than the steel board: its edge there is rounded over...
    MoldedPlastic
    {
        bevel: 7
        bevelLeft: false
        bevelTop: false
        bevelBottom: false
    }
    // ...and casts a shadow on the steel
    Rectangle
    {
        x: parent.width
        width: 10
        height: parent.height
        gradient: Gradient
        {
            orientation: Gradient.Horizontal
            GradientStop { position: 0.0; color: Qt.rgba(Theme.shade.r, Theme.shade.g, Theme.shade.b, 0.35) }
            GradientStop { position: 1.0; color: Qt.rgba(Theme.shade.r, Theme.shade.g, Theme.shade.b, 0) }
        }
    }

    ColumnLayout
    {
        anchors.fill: parent
        anchors.margins: 12
        spacing: 8

        // which group of parts the list shows
        SelectorDial
        {
            sandbox: sidebar.sandbox
            Layout.fillWidth: true
            Layout.preferredHeight: implicitHeight
        }

        // the tiles of the chosen group, and the wheel that scrolls them. Everything that depends on the
        // group (Custom's "+ new" and note too) is inside the list, so this row, and the wheel centered
        // in it, stays put whichever group is shown
        RowLayout
        {
            Layout.fillWidth: true
            Layout.fillHeight: true
            spacing: 4

            // not flickable by mouse (drags start ghosts): the mouse wheel or the scroll wheel scroll it
            Flickable
            {
                id: palette
                objectName: "paletteList"
                Layout.fillWidth: true
                Layout.fillHeight: true
                clip: true
                interactive: false
                contentWidth: width
                contentHeight: content.implicitHeight

                // a new group starts at the top
                Connections
                {
                    target: sandbox
                    function onPaletteCategoryChanged() { palette.contentY = 0 }
                }

                WheelHandler
                {
                    target: null
                    onWheel: (event) => wheel.scrollBy(-event.angleDelta.y / 2)
                }

                ColumnLayout
                {
                    id: content
                    width: palette.width
                    spacing: 6

                    // Custom: "+ new" opens the editor (not inside the editor itself); a note while there are none
                    KeyButton
                    {
                        objectName: "newCircuitKey"
                        visible: sandbox.paletteCategory === "custom" && !sandbox.editorMode
                        Layout.alignment: Qt.AlignRight
                        text: "+ new"
                        fontPx: Theme.fontSmall
                        onClicked: sandbox.custom_circuit()
                    }
                    Text
                    {
                        visible: sandbox.paletteCategory === "custom" && tileRepeater.count === 0
                        Layout.fillWidth: true
                        wrapMode: Text.WordWrap
                        color: Theme.panelTextMuted
                        font.pixelSize: Theme.fontSmall
                        text: sandbox.editorMode ? "No other custom circuits to use here."
                                                : "No custom circuits yet. Click + new to build one."
                    }

                    // one tile per row
                    GridLayout
                    {
                        id: grid
                        Layout.fillWidth: true
                        columns: 1
                        rowSpacing: 6

                        Repeater
                        {
                            id: tileRepeater
                            model: sandbox.sectionTiles(sandbox.paletteCategory)

                            delegate: Rectangle
                            {
                                id: tile
                                objectName: "tile_" + modelData.label
                                readonly property string kind: modelData.kind
                                readonly property var params: modelData.params
                                readonly property bool isCustom: modelData.kind === "CUSTOM"
                                readonly property var menu: tileMenu     // Edit... / Delete... (custom tiles)
                                Layout.fillWidth: true
                                Layout.preferredHeight: slot.height + 26
                                radius: 4
                                // no background: the icon sits on the plastic. The invisible border marks the
                                // tile's area for the text checks (tests/qml/tst_look.qml)
                                color: "transparent"
                                border.color: "transparent"
                                border.width: 1

                                // a faint highlight under the mouse
                                Rectangle
                                {
                                    anchors.fill: parent
                                    radius: parent.radius
                                    color: Theme.wellHover
                                    visible: tileMouse.containsMouse
                                }

                                // fixed-size slot for the preview icon (fixed so it is valid before layout)
                                Item
                                {
                                    id: slot
                                    width: 112
                                    height: 68
                                    anchors.horizontalCenter: parent.horizontalCenter
                                    y: 4
                                }

                                Text
                                {
                                    anchors.horizontalCenter: parent.horizontalCenter
                                    anchors.bottom: parent.bottom
                                    anchors.bottomMargin: 3
                                    text: modelData.label
                                    width: Math.min(implicitWidth, tile.width - 6)
                                    elide: Text.ElideRight
                                    color: Theme.panelText
                                    font.pixelSize: Theme.fontTiny
                                }

                                Component.onCompleted:
                                {
                                    var icon = sandbox.createPart(tile.kind, tile.params, slot, { preview: true })
                                    // shrink to fit the slot
                                    var s = Math.min(1, slot.width / icon.width, slot.height / icon.height)
                                    icon.transformOrigin = Item.TopLeft
                                    icon.scale = s
                                    icon.x = (slot.width - icon.width * s) / 2
                                    icon.y = (slot.height - icon.height * s) / 2
                                }

                                // dragging a tile spawns a real item that follows the mouse
                                MouseArea
                                {
                                    id: tileMouse
                                    property var ghost: null

                                    anchors.fill: parent
                                    hoverEnabled: true
                                    preventStealing: true
                                    acceptedButtons: Qt.LeftButton | Qt.RightButton

                                    onPressed: (mouse) =>
                                    {
                                        if (mouse.button === Qt.RightButton)
                                        {
                                            // custom circuits: Edit... / Delete... (sandbox only)
                                            if (tile.isCustom && !sandbox.editorMode)
                                                tileMenu.popup()
                                            return
                                        }
                                        var p = mapToItem(sandbox.contentItem, mouse.x, mouse.y)
                                        // drawn at the canvas zoom so it matches what lands (scales about its center)
                                        ghost = sandbox.createPart(tile.kind, tile.params, sandbox.contentItem, { z: 100, scale: sandbox.zoom })
                                        ghost.x = p.x - ghost.width / 2
                                        ghost.y = p.y - ghost.height / 2
                                    }
                                    onPositionChanged: (mouse) =>
                                    {
                                        if (!ghost)
                                            return
                                        var p = mapToItem(sandbox.contentItem, mouse.x, mouse.y)
                                        ghost.x = p.x - ghost.width / 2
                                        ghost.y = p.y - ghost.height / 2
                                    }
                                    onReleased:
                                    {
                                        if (!ghost)
                                            return
                                        sandbox.dropGate(ghost)
                                        ghost = null
                                    }
                                }

                                Menu
                                {
                                    id: tileMenu
                                    objectName: "tileMenu_" + modelData.label
                                    MenuItem
                                    {
                                        text: "Edit…"
                                        onTriggered: sandbox.edit_circuit(tile.params.name)
                                    }
                                    MenuItem
                                    {
                                        text: "Delete…"
                                        onTriggered: sandbox.requestDelete(tile.params.name)
                                    }
                                }
                            }
                        }
                    }
                }
            }

            ScrollWheel
            {
                id: wheel
                flickable: palette
                Layout.fillHeight: true
                Layout.preferredWidth: implicitWidth
            }
        }

        RowLayout
        {
            Layout.fillWidth: true
            spacing: 8

            //submit button: builds the circuit in the event simulator and runs it (instant / step)
            KeyButton
            {
                id: customButton
                objectName: "submitButton"
                visible: !sandbox.editorMode     // the editor only previews
                Layout.fillWidth: true
                Layout.preferredHeight: 40
                text: "submit"
                onClicked:
                {
                    var nl = sandbox.getNetlist()
                    sandbox.user_submit(nl.nets, nl.gates, nl.inputs, nl.outputs, sandbox.evalMode)
                }
            }
            //clear button: removes everything and resets the sandbox to its launch state
            KeyButton
            {
                id: clearButton
                objectName: "clearButton"
                Layout.fillWidth: true
                Layout.preferredHeight: 40
                text: "clear"
                onClicked: sandbox.clearAll()
            }
        }
    }
}
