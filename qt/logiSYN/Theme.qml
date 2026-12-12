pragma Singleton
import QtQuick

/**
 * @file Theme.qml
 * @brief Every colour, text size and animation timing of the Sandbox UI, in one place.
 *
 * The QML files use these names instead of literal values, so restyling the UI means editing this
 * file only. Names say what a value is for, not what it looks like: two roles may share a value
 * today and still be changed separately later.
 */
QtObject
{
    // ---- surfaces
    readonly property color canvas: "#1e2127"        // the board (and the dark outline of pins)
    readonly property color offBoard: "#16181d"      // canvas area outside the board
    readonly property color gridDot: "#2d333b"
    readonly property color panel: "#2b2f38"         // sidebar, settings box, cards, notices, bus labels
    readonly property color control: "#3a404c"       // buttons, tiles, panel border
    readonly property color controlHover: "#4a5160"
    readonly property color tileHover: "#454c59"
    readonly property color headerHover: "#353a45"
    readonly property color highlight: "#58a6ff"     // selection, card borders, help headings

    // ---- text
    readonly property color textStrong: "white"
    readonly property color text: "#c9d1d9"
    readonly property color textMuted: "#6e7681"
    readonly property color textError: "#f85149"

    // ---- parts
    readonly property color partFill: "#3b4252"
    readonly property color partStroke: "#e6edf3"
    readonly property color partLabel: "#c9d1d9"     // pin labels of boxes
    readonly property color inputOn: "#2ea043"       // lit 1-bit INPUT
    readonly property color outputOn: "#d29922"      // lit 1-bit OUTPUT
    readonly property color previewPin: "#8b949e"    // pins of the palette icons
    readonly property color mismatch: "#d29922"      // snap ring: the pin has another width

    // ---- wires
    readonly property color wireDisconnected: "#6e7681" // 1-bit wire / pin not connected (wires also dashed)
    readonly property color wireConnected: "white"
    readonly property color wireOff: "gray"             // simulated 0
    readonly property color wireOn: "#2ea043"           // simulated 1
    readonly property color wireUnknown: "#d29922"      // simulated X or Z
    readonly property color wireUnevaluated: "#a371f7"  // preview: value not guaranteed
    readonly property var busColors: ["#2dd4bf", "#60a5fa", "#e879f9", "#fb923c"]  // 2-4, 5-8, 9-16, 17-32 bits

    // ---- text sizes, in pixels at 100% zoom
    readonly property int fontMin: 11      // nothing smaller (tests/qml/tst_look.qml checks every text)
    readonly property int fontHeading: 16   // "Gates", "Help"
    readonly property int fontSymbol: 16    // zoom bar − / +
    readonly property int fontMark: 14      // "?" button
    readonly property int fontTitle: 13     // section headers, card titles, INPUT / OUTPUT captions
    readonly property int fontBody: 12      // card and help text, box titles
    readonly property int fontKey: 12       // button legends (uppercase, bold)
    readonly property int fontSmall: 11     // notes, box pin labels, "+ new"
    readonly property int fontTiny: 11     // palette tile names, gate names, bus width labels
    readonly property string canvasFontFamily: "sans-serif"   // text painted on canvases

    // ---- buttons: ivory keycaps seen from slightly above (KeyCap.qml; the start menu's keys,
    //      keybutton.cpp, use the same colours with a deeper key)
    readonly property real keySideAngle: 120       // the key's sides run this way from its face, degrees
                                                   // clockwise from "right": 90 = down, 120 = down-left
    readonly property real keyHeight: 6            // how far a key stands out of the panel at rest
    readonly property real keyTravel: 4            // how far it sinks when pressed
    readonly property real keyTaper: 2             // base larger than the face on every side (the slope)
    readonly property real keySocket: 1.5          // hole in the panel larger than the base on every side
    readonly property real keyLetterSpacing: 1
    readonly property real keyDimmed: 0.5          // opacity of a key that can't do anything now (undo)
    readonly property color keyTopLight: "#f8f2e2" // face, top-left corner (ivory)
    readonly property color keyTop: "#ece3cc"      // face, bottom-right corner
    readonly property color keySide: "#d9ceb3"     // the left side
    readonly property color keyBottom: "#bfb294"   // the side below the face
    readonly property color keyEdge: "#d22b2519"   // outline
    readonly property color keyCrease: "#542b2519" // where the face meets the sides
    readonly property color keyRim: "#beffffff"    // light on the face's top-left rim
    readonly property color keyHole: "#60000000"   // darkens the panel in the hole around the key
    readonly property color keyLegend: "#141210"

    // ---- drawables: which file draws what. Swap one for another file with the same contract
    //      (see the file's header); its look / motion parameters default to the values in this file.
    readonly property url buttonFace: Qt.resolvedUrl("KeyCap.qml")             // every button (KeyButton.qml)
    readonly property url gateSymbol: Qt.resolvedUrl("GateSymbol.qml")         // AND ... BUF
    readonly property url boxSymbol: Qt.resolvedUrl("BoxSymbol.qml")           // adder, mux, flip-flops, custom...
    readonly property url terminalSymbol: Qt.resolvedUrl("TerminalSymbol.qml") // INPUT / OUTPUT
    readonly property url partSelection: Qt.resolvedUrl("SelectionRing.qml")   // selected part
    readonly property url netSelection: Qt.resolvedUrl("NetGlow.qml")          // selected wire / junction: its net
    readonly property url gridLayer: Qt.resolvedUrl("GridLayer.qml")           // board background
    readonly property url wireLayer: Qt.resolvedUrl("WireLayer.qml")           // wires, junctions, bus labels

    // ---- animation timings, in milliseconds
    readonly property int selectionDashMs: 450   // selection ring: one dash moves by one dash length
    readonly property int glowPulseMs: 650       // selected net glow: half a pulse (fade in or out)
    readonly property int keyPressMs: 45         // a button sinks
    readonly property int keyReleaseMs: 150      // and springs back (overshooting a little)
}
