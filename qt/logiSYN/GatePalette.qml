import QtQuick
import QtQuick.Controls
import QtQuick.Layouts

/**
 * @file GatePalette.qml
 * @brief The sidebar: collapsible Simple / Complex / Custom / I/O sections of draggable tiles,
 *        the Custom tile menu (Edit... / Delete...), and the submit / clear buttons.
 */

Rectangle
{
    /// The Sandbox window this belongs to (all state and functions live there).
    required property var sandbox

    Layout.preferredWidth: 190
    Layout.fillHeight: true
    color: Theme.panel
    z: 10 //draw above the canvas so dragged tiles aren't hidden

    ColumnLayout
    {
        anchors.fill: parent
        anchors.margins: 12
        spacing: 8

        Text
        {
            text: "Gates"
            color: Theme.textStrong
            font.pixelSize: Theme.fontHeading
            font.bold: true
        }

        // collapsible sections; not flickable by mouse (drags start ghosts), wheel / scrollbar scroll it
        Flickable
        {
            id: palette
            Layout.fillWidth: true
            Layout.fillHeight: true
            clip: true
            interactive: false
            contentWidth: width
            contentHeight: sections.implicitHeight
            // the scrollbar gets its own strip (sections shrink when it shows) instead of covering tiles
            readonly property bool overflowing: contentHeight > height
            ScrollBar.vertical: ScrollBar { id: paletteBar; policy: palette.overflowing ? ScrollBar.AlwaysOn : ScrollBar.AlwaysOff }

            WheelHandler
            {
                target: null
                onWheel: (event) =>
                {
                    palette.contentY = Math.max(0, Math.min(palette.contentHeight - palette.height,
                                                            palette.contentY - event.angleDelta.y / 2))
                }
            }

            ColumnLayout
            {
                id: sections
                width: palette.width - (palette.overflowing ? paletteBar.width + 4 : 0)
                spacing: 6

                Repeater
                {
                    model: [
                        { id: "simple", title: "Simple gates", open: true, collapsible: true },
                        { id: "complex", title: "Complex", open: false, collapsible: true },
                        { id: "custom", title: "Custom", open: true, collapsible: true },
                        { id: "io", title: "I/O", open: true, collapsible: false }
                    ]

                    delegate: ColumnLayout
                    {
                        id: section
                        objectName: "section_" + modelData.id
                        property bool open: modelData.open
                        Layout.fillWidth: true
                        spacing: 6

                        // header: click to open / close
                        Rectangle
                        {
                            objectName: "header_" + modelData.id
                            Layout.fillWidth: true
                            Layout.preferredHeight: 26
                            radius: 4
                            color: modelData.collapsible && hdr.containsMouse ? Theme.headerHover : "transparent"

                            Text
                            {
                                x: 4
                                anchors.verticalCenter: parent.verticalCenter
                                text: (modelData.collapsible ? (section.open ? "▾ " : "▸ ") : "─ ") + modelData.title
                                color: Theme.text
                                font.pixelSize: Theme.fontTitle
                                font.bold: true
                            }

                            MouseArea
                            {
                                id: hdr
                                anchors.fill: parent
                                hoverEnabled: true
                                enabled: modelData.collapsible
                                cursorShape: modelData.collapsible ? Qt.PointingHandCursor : Qt.ArrowCursor
                                onClicked: section.open = !section.open
                                ToolTip.visible: modelData.id === "custom" && containsMouse && sandbox.circuitsDir !== ""
                                ToolTip.text: "Saved in " + sandbox.circuitsDir
                                ToolTip.delay: 600
                            }

                            // Custom: "+ new" opens the editor (not inside the editor itself)
                            Rectangle
                            {
                                visible: modelData.id === "custom" && !sandbox.editorMode
                                anchors.right: parent.right
                                anchors.verticalCenter: parent.verticalCenter
                                width: 48
                                height: 20
                                radius: 3
                                color: newMouse.containsMouse ? Theme.accent : Theme.control
                                Text { anchors.centerIn: parent; text: "+ new"; color: Theme.textStrong; font.pixelSize: Theme.fontSmall }
                                MouseArea
                                {
                                    id: newMouse
                                    anchors.fill: parent
                                    hoverEnabled: true
                                    onClicked: sandbox.custom_circuit()
                                }
                            }
                        }

                        Text
                        {
                            visible: section.open && modelData.id === "custom" && tileRepeater.count === 0
                            Layout.fillWidth: true
                            wrapMode: Text.WordWrap
                            color: Theme.textMuted
                            font.pixelSize: Theme.fontSmall
                            text: sandbox.editorMode ? "No other custom circuits to use here."
                                                    : "No custom circuits yet. Click + new to build one."
                        }

                        GridLayout
                        {
                            visible: section.open
                            Layout.fillWidth: true
                            columns: 2
                            columnSpacing: 6
                            rowSpacing: 6

                            Repeater
                            {
                                id: tileRepeater
                                model: sandbox.sectionTiles(modelData.id)

                                delegate: Rectangle
                                {
                                    id: tile
                                    objectName: "tile_" + modelData.label
                                    readonly property string kind: modelData.kind
                                    readonly property var params: modelData.params
                                    readonly property bool isCustom: modelData.kind === "CUSTOM"
                                    readonly property var menu: tileMenu     // Edit... / Delete... (custom tiles)
                                    Layout.fillWidth: true
                                    Layout.preferredHeight: 58
                                    radius: 4
                                    color: tileMouse.containsMouse ? Theme.tileHover : Theme.control

                                    // fixed-size slot for the preview icon (fixed so it is valid before layout)
                                    Item
                                    {
                                        id: slot
                                        width: 56
                                        height: 34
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
                                        color: Theme.text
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
                                            // drawn at the canvas zoom so it matches what lands (scales about its centre)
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
            }
        }


        RowLayout
        {
            Layout.fillWidth: true
            spacing: 8

            //submit button: builds the circuit in the event simulator and runs it (instant / step)
            Rectangle
            {
                id: customButton
                objectName: "submitButton"
                visible: !sandbox.editorMode     // the editor only previews
                Layout.fillWidth: true
                Layout.preferredHeight: 40
                color: Theme.plainButton
                Text { anchors.centerIn: parent; text: "submit" }

                MouseArea
                {
                    anchors.fill: parent
                    onClicked:
                    {
                        var nl = sandbox.getNetlist()
                        sandbox.user_submit(nl.nets, nl.gates, nl.inputs, nl.outputs, sandbox.evalMode)
                    }
                }
            }
            //clear button: removes everything and resets the sandbox to its launch state
            Rectangle
            {
                id: clearButton
                objectName: "clearButton"
                Layout.fillWidth: true
                Layout.preferredHeight: 40
                color: Theme.plainButton
                Text { anchors.centerIn: parent; text: "clear" }

                MouseArea
                {
                    anchors.fill: parent
                    onClicked: sandbox.clearAll()
                }
            }
        }
    }
}
