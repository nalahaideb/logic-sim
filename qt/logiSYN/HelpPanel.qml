import QtQuick
import QtQuick.Controls
import QtQuick.Layouts

/**
 * @file HelpPanel.qml
 * @brief The "?" help: every gesture and shortcut, grouped. Opened from the toolbar's "?" button
 *        (or F1); closes on Esc, a click elsewhere, or "?" again.
 *
 * Its parent is the "?" button (CloseOnPressOutsideParent), so a click on "?" toggles it instead of
 * closing and immediately reopening it. To document a new feature, add a row to @c sections.
 */
Popup
{
    id: panel
    objectName: "helpPanel"

    /// The Sandbox window this belongs to (all state and functions live there).
    required property var sandbox

    /// Groups of [gesture / keys, what it does] rows; the editor gets its own last group.
    readonly property var sections: [
        { title: "Parts", rows: [
            ["Drag a tile", "place a part on the canvas"],
            ["Drag a part", "move it (snaps to the grid)"],
            ["Click a part", "select it; parts with settings show them top left"],
            ["Right-click / Del", "delete it (its wires stay, with loose ends)"],
            ["Hover " + (sandbox.hoverDelay / 1000) + " s", "details of a wire or complex part (live preview only)"] ] },
        { title: "Wires", rows: [
            ["Drag from a pin", "draw a wire (Shift: always a new one)"],
            ["Drag on empty canvas", "draw a wire with a loose start"],
            ["Drag from a wire", "branch it: adds a junction"],
            ["Drag a junction", "move it; drop it on a pin or junction to connect"],
            ["Drag a loose (dashed) end", "move it; drop it on a pin to connect"],
            ["Right-click a wire / pin", "delete that wire / every wire on the pin"],
            ["Buses", "multi-bit wires (2–32 bits) only connect to pins of the same width; the width is shown under the wire"],
            ["SPLITTER (Complex)", "bus → single bits: gates only take single bits, so split a bus to use some of its bits"],
            ["MERGER (Complex)", "single bits → bus: gather gate outputs into one multi-bit wire"] ] },
        { title: "Inputs & simulation", rows: [
            ["Double-click an INPUT", "toggle it (1-bit)"],
            ["Select an INPUT / OUTPUT", "set its width (1–32 bits); a bus INPUT's value is typed in decimal"],
            ["submit", "run the real simulator on the canvas"],
            ["instant / step / next", "run to the end, or one step at a time"],
            ["1-bit wire colours", "green 1 · grey 0 · purple not guaranteed (preview) · amber X/Z · white no value yet"],
            ["Bus colours", "teal 2–4 · blue 5–8 · fuchsia 9–16 · orange 17–32 bits (thicker as they grow)"],
            ["Dull + dashed", "not connected (to two pins): the dull version of the wire's colour"] ] },
        { title: "Selecting & undo", rows: [
            ["Click", "select a part, wire or junction (a wire's whole net glows)"],
            ["Click empty canvas / Esc", "deselect"],
            ["Ctrl+Z / undo", "undo the last change"] ] },
        { title: "View", rows: [
            ["− slider + 100% fit", "zoom bar (bottom right)"],
            ["Ctrl + / Ctrl − / Ctrl+0", "zoom in / out / 100%"],
            ["F", "fit everything in view"],
            ["Ctrl+wheel", "zoom around the cursor"],
            ["Scrollbars / arrows / middle-drag", "pan (Shift+arrows: faster)"] ] },
        sandbox.editorMode
        ? { title: "Custom circuit editor", rows: [
            ["INPUT / OUTPUT", "the circuit's pins, top to bottom"],
            ["Select an INPUT / OUTPUT", "rename that pin"],
            ["Name + Done", "save the circuit (Done stays grey until it's valid)"],
            ["Cancel", "close without saving"] ] }
        : { title: "Custom circuits", rows: [
            ["custom circuit / + new", "build a new circuit in the editor"],
            ["Right-click a Custom tile", "Edit… or Delete… that circuit"] ] }
    ]

    x: (parent ? parent.width : 0) / 2 - width / 2
    y: (parent ? parent.height : 0) + 12
    margins: 8                      // stays inside the window
    width: 560
    height: Math.min(content.implicitHeight + topPadding + bottomPadding,
                     (sandbox.height || 600) - 80)
    padding: 14
    closePolicy: Popup.CloseOnEscape | Popup.CloseOnPressOutsideParent
    focus: true                     // CloseOnEscape needs keyboard focus on the popup

    background: Rectangle
    {
        color: "#2b2f38"
        border.color: "#58a6ff"
        radius: 6
    }

    contentItem: Flickable
    {
        clip: true
        contentWidth: width
        contentHeight: content.implicitHeight
        boundsBehavior: Flickable.StopAtBounds
        ScrollBar.vertical: ScrollBar { policy: ScrollBar.AsNeeded }

        ColumnLayout
        {
            id: content
            width: parent.width
            spacing: 4

            Text
            {
                text: "Help"
                color: "white"
                font.pixelSize: 16
                font.bold: true
            }

            Repeater
            {
                model: panel.sections
                delegate: ColumnLayout
                {
                    Layout.fillWidth: true
                    Layout.topMargin: 6
                    spacing: 2

                    Text
                    {
                        text: modelData.title
                        color: "#58a6ff"
                        font.pixelSize: 13
                        font.bold: true
                    }

                    GridLayout
                    {
                        Layout.fillWidth: true
                        columns: 2
                        columnSpacing: 14
                        rowSpacing: 2

                        Repeater
                        {
                            // rows are [gesture, description] pairs: flattened, the grid takes them in turn
                            model: [].concat.apply([], modelData.rows)
                            delegate: Text
                            {
                                // even index = gesture / keys, odd index = what it does
                                Layout.preferredWidth: index % 2 === 0 ? 190 : -1
                                Layout.fillWidth: index % 2 === 1
                                text: modelData
                                color: index % 2 === 0 ? "white" : "#c9d1d9"
                                font.pixelSize: 12
                                font.bold: index % 2 === 0
                                wrapMode: Text.WordWrap
                            }
                        }
                    }
                }
            }
        }
    }
}
