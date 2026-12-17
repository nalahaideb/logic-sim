import QtQuick

/**
 * @file Part.qml
 * @brief One placed part (or palette icon): its state, mouse handling and pins.
 *        Pins come from sandbox.partSpec(kind, params), in the core's pin order.
 *        What it looks like is drawn by swappable components picked in Theme.qml: the symbol
 *        (GateSymbol / BoxSymbol / SwitchPanel / LampPanel / DigitSymbol) and the selection indicator (SelectionRing).
 */

Item
{
    id: g
    /// The Sandbox window this belongs to (all state and functions live there).
    required property var sandbox

    property string kind: "AND"
    property var params: ({})        // per-part settings, see defaultParams() / setParams()
    property bool preview: false     // true for the icons in the palette
    property real value: 0           // INPUT only: 0 / 1, or the bus value (0 .. 2^bits - 1)
    property string level: "?"       // OUTPUT only: "0", "1", "X"... set by sandbox.setOutputs()
    property string label: ""        // INPUT / OUTPUT only
    property int gateId: -1
    readonly property var spec: sandbox.partSpec(kind, params)
    readonly property bool isTerminal: spec.terminal === true
    readonly property bool isBox: spec.box === true      // complex parts: labeled box
    readonly property int inCount: spec.ins.length
    readonly property int outCount: spec.outs.length
    // pins can change only with settings (bits, SET/RESET, ...) or a custom circuit edit
    // (INPUT / OUTPUT only change their pin's width, never the pin count)
    readonly property bool resizable: kind === "CUSTOM" || (!isTerminal && Object.keys(sandbox.defaultParams(kind)).length > 0)
    readonly property int bits: spec.params.bits || 1     // INPUT / OUTPUT width
    readonly property bool lit: !preview && bits === 1 && (kind === "INPUT" ? value !== 0 : level === "1")
    readonly property string caption: preview ? (kind === "INPUT" ? "IN" : "OUT")
                                              : label + " = " + (kind === "INPUT" ? String(value)
                                                                 : bits === 1 ? level : sandbox.decimalOf(level))
    property alias pinRepeater: pins

    width: spec.width
    height: spec.height

    /**
     * @brief Y of pin @p i of @p n on one side, shared by the pins and the box labels.
     *
     * Boxes spread their pins evenly; simple gates keep their pins at 30% / 70% (one pin: 50%),
     * where the drawn leads are.
     */
    function pinY(i, n)
    {
        if (isBox)
            return (i + 1) * height / (n + 1)
        return n === 1 ? height / 2 : (i === 0 ? height * 0.3 : height * 0.7)
    }

    /// INPUT: the bit whose switch is at (x, y) (part coordinates), or -1 (parts.js bitPanel).
    function switchAt(x, y)
    {
        var s = spec.cells || [], cell = spec.cellSize
        for (var k = 0; k < s.length; ++k)
            if (Math.abs(x - s[k].x) <= cell.width / 2 && Math.abs(y - s[k].y) <= cell.height / 2)
                return k
        return -1
    }

    onXChanged: sandbox.partMoved()
    onYChanged: sandbox.partMoved()

    /// True while this part is the selection (shows the selection indicator).
    readonly property bool selected: !preview && sandbox.selected !== null && sandbox.selected.ref === g

    // the symbol: drawn by the component Theme.qml picks for this kind of part (contract: GateSymbol.qml)
    Loader
    {
        id: symbol
        anchors.fill: parent
        readonly property url drawable: g.kind === "INPUT" ? Theme.inputSymbol : g.kind === "OUTPUT" ? Theme.outputSymbol
                                      : g.kind === "DISPLAY" ? Theme.displaySymbol
                                      : g.isBox ? Theme.boxSymbol : Theme.gateSymbol
        onDrawableChanged: setSource(drawable, { part: g })
        Component.onCompleted: setSource(drawable, { part: g })
    }

    // the selection indicator, behind the part (contract: SelectionRing.qml); none for palette icons
    Loader
    {
        anchors.fill: parent
        z: -1
        Component.onCompleted: if (!g.preview) setSource(Theme.partSelection, { part: g })
    }

    // left: select (and drag to move), double-click flips an INPUT's switch; right: delete
    MouseArea
    {
        property real sx: 0
        property real sy: 0

        anchors.fill: parent
        enabled: !g.preview
        acceptedButtons: Qt.LeftButton | Qt.RightButton
        hoverEnabled: true          // hover info window for complex parts (sandbox.hoverPart)
        drag.target: (pressedButtons & Qt.RightButton) ? null : g

        onEntered: sandbox.hoverPart(g, mouseX, mouseY)
        onExited: sandbox.hoverEnd(g)
        onPositionChanged: (mouse) =>
        {
            if (!pressed)
                sandbox.hoverPart(g, mouse.x, mouse.y)
        }
        drag.minimumX: 0
        drag.maximumX: sandbox.board.width - g.width
        drag.minimumY: 0
        drag.maximumY: sandbox.board.height - g.height

        onPressed: (mouse) =>
        {
            sandbox.hideHover()
            if (mouse.button === Qt.RightButton)
            {
                sandbox.deleteGate(g)
                return
            }
            sx = g.x
            sy = g.y
            sandbox.select("gate", g)
        }
        onReleased: (mouse) =>
        {
            if (mouse.button !== Qt.LeftButton)
                return
            sandbox.snapToGrid(g)
            if (g.x !== sx || g.y !== sy)
            {
                var ox = sx, oy = sy
                sandbox.pushUndo(function() { g.x = ox; g.y = oy }, false)
            }
        }
        onDoubleClicked: (mouse) =>
        {
            if (mouse.button !== Qt.LeftButton || g.kind !== "INPUT")
                return
            // a 1-bit INPUT flips wherever it is double-clicked (as before); a bus only on a switch
            var k = g.bits === 1 ? 0 : g.switchAt(mouse.x, mouse.y)
            if (k >= 0)
                sandbox.toggleInputBit(g, k)
        }
    }

    // pins: indices 0..inCount-1 are inputs, then the outputs (spec order = the core's pin order).
    // Resizable parts get a fixed pool of maxPins pins and only the first inCount + outCount are
    // active: changing a part's settings never destroys pins that wires / undo still point at.
    // Every other part gets exactly its own pins.
    Repeater
    {
        id: pins
        model: (g.preview || !g.resizable) ? g.inCount + g.outCount : sandbox.maxPins

        delegate: Rectangle
        {
            readonly property var gate: g
            readonly property int pinIndex: index
            readonly property bool active: index < g.inCount + g.outCount
            readonly property bool isOutput: index >= g.inCount
            /// Width in bits (1 except bus pins of INPUT / OUTPUT / SPLITTER / MERGER / custom ports).
            readonly property int bits: !active ? 1 : ((isOutput ? g.spec.outWidths[index - g.inCount] : g.spec.inWidths[index]) || 1)
            // (|| "": bindings can briefly see the new spec before `active` updates)
            readonly property string pinLabel: (!active ? "" : (isOutput ? g.spec.outs[index - g.inCount] : g.spec.ins[index])) || ""
            property bool connected: false                   // set by sandbox.refreshPins()
            readonly property real cx: g.x + x + width / 2    // center, in canvas coordinates
            readonly property real cy: g.y + y + height / 2

            width: 12
            height: 12
            radius: 6
            // 1-bit: white when connected, dull when not; bus: its width color (dull when not
            // connected) inside a white ring
            readonly property color stateColor: g.preview ? Theme.previewPin
                 : bits > 1 ? (connected ? sandbox.busColor(bits) : sandbox.dull(sandbox.busColor(bits)))
                 : (connected ? sandbox.wireConnected : sandbox.wireDisconnected)
            // every pin is a metal ball, with that color as its ring
            readonly property bool metal: true
            color: stateColor
            gradient: metal ? ball : null
            border.color: metal ? stateColor : bits > 1 && !g.preview ? Theme.wireConnected : Theme.wireOutline
            border.width: metal || (bits > 1 && !g.preview) ? 2 : 1
            Gradient
            {
                id: ball
                GradientStop { position: 0.0; color: Theme.chromeLight }
                GradientStop { position: 1.0; color: Theme.chromeDark }
            }
            visible: active
            x: isOutput ? g.width - 6 : -6
            readonly property int sideIndex: isOutput ? index - g.inCount : index
            readonly property int sideCount: isOutput ? g.outCount : g.inCount
            y: (active ? g.pinY(sideIndex, sideCount) : 0) - 6

            // snap hint: ring around the pin a dragged wire end / junction will connect to
            Rectangle
            {
                anchors.centerIn: parent
                width: 22
                height: 22
                radius: 11
                color: "transparent"
                border.width: 2
                visible: sandbox.snapPin === parent
                // amber: this pin has a different width than the wire / junction being dropped
                border.color: sandbox.snapOk ? sandbox.selectColor : Theme.mismatch
            }

            // left: draw / pick up a wire (Shift: always a new one); right: delete its wires
            MouseArea
            {
                anchors.fill: parent
                anchors.margins: -5
                enabled: !g.preview && parent.active
                acceptedButtons: Qt.LeftButton | Qt.RightButton

                onPressed: (mouse) =>
                {
                    if (mouse.button === Qt.RightButton)
                    {
                        sandbox.deletePinWires(parent)
                        return
                    }
                    var p = mapToItem(sandbox.board, mouse.x, mouse.y)
                    sandbox.pressPin(parent, p.x, p.y, (mouse.modifiers & Qt.ShiftModifier) !== 0)
                }
                onPositionChanged: (mouse) =>
                {
                    var p = mapToItem(sandbox.board, mouse.x, mouse.y)
                    sandbox.dragWire(p.x, p.y)
                }
                onReleased: (mouse) =>
                {
                    if (mouse.button !== Qt.LeftButton)
                        return
                    var p = mapToItem(sandbox.board, mouse.x, mouse.y)
                    sandbox.finishWire(p.x, p.y)
                }
            }
        }
    }
}
