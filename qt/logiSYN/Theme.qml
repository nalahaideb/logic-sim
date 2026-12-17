pragma Singleton
import QtQuick

/**
 * @file Theme.qml
 * @brief Every color, text size and animation timing of the Sandbox UI, in one place.
 *
 * The QML files use these names instead of literal values, so restyling the UI means editing this
 * file only. Names say what a value is for, not what it looks like: two roles may share a value
 * today and still be changed separately later.
 */
QtObject
{
    // ---- surfaces: a brushed steel board (GridLayer.qml), a plastic sidebar (MoldedPlastic.qml) and
    //      steel panels (BrushedSteel.qml)
    readonly property color canvas: "#9ea3a8"        // the board: brushed steel, darker than the panels and the
                                                     // I/O plates
    readonly property color offBoard: "#2a2e33"      // canvas area outside the board: dark gunmetal
    readonly property color gridDot: "#6f757d"
    readonly property color panel: "#c3c8ce"         // steel panels (notices),
                                                     // under their brushed texture

    // ---- plastics: matte faceplates (the sidebar, settings box, hover card, oscilloscope, zoom panel; the
    //      start menu in faceplate.cpp). They stand higher than the steel: rounded edges (MoldedPlastic
    //      bevel) and a shadow (PanelShadow.qml)
    readonly property color plasticPebble: "#bdb7a8"   // warm pebble gray (IBM System/360 era)
    readonly property color plasticKhaki: "#a99d84"    // khaki / tan (Commodore 64)
    readonly property color plasticSeafoam: "#8db5a8"  // control-room seafoam
    readonly property color plastic: plasticPebble     // the one in use
    readonly property real plasticGrainStrength: 0.08  // opacity of the strongest speck
    readonly property color shine: "white"           // light: brush marks, specks, lit edges
    readonly property color shade: "black"           // dark: brush marks, specks, shaded edges, shadows
    readonly property real steelGrainStrength: 0.06  // opacity of the strongest brush mark
    readonly property color wireLabel: "#2b2f38"     // bus width labels on wires
    readonly property color control: "#3a404c"       // zoom buttons
    readonly property color controlHover: "#4a5160"
    readonly property color highlight: "#1f6feb"     // selection on the board

    // ---- text on dark things: zoom buttons (and the old box drawing, TerminalSymbol.qml)
    readonly property color textStrong: "white"

    // ---- text on the steel board (toolbar status, editor hint)
    readonly property color boardText: "#1d2126"
    readonly property color boardError: "#a3241c"

    // ---- text on the steel panels
    readonly property color panelTextStrong: "#15181c"  // headings, titles
    readonly property color panelText: "#2b3036"
    readonly property color panelTextMuted: "#454b53"

    // ---- parts: a solid dark gray molded plastic body on the board, with flat copper traces from the
    //      metal pins to it (GateSymbol.qml, BoxSymbol.qml)
    readonly property color gatePlastic: "#474a50"   // the plastic
    readonly property color partShadow: "#73000000"  // the shadow a part casts down-right
    readonly property color partInk: "white"         // names, titles, pin names and clock marks, on the plastic
    readonly property color copper: "#c47a3c"        // the traces, pin to body
    readonly property color copperEdge: "#7b4a22"    //   their edges
    readonly property color wellHover: "#26ffffff"   // a palette tile under the mouse (lightens the plastic)

    // ---- the old part drawing (TerminalSymbol.qml, kept to swap back to)
    readonly property color partFill: "#3b4252"
    readonly property color partStroke: "#e6edf3"
    readonly property color inputOn: "#2ea043"       // lit 1-bit INPUT
    readonly property color outputOn: "#d29922"      // lit 1-bit OUTPUT
    readonly property color previewPin: "#8b949e"    // pins of the palette icons
    readonly property color mismatch: "#a36a00"      // snap ring: the pin has another width

    // ---- wires
    // (bright, each with a dark outline (WireLayer.qml) so they read on the steel board)
    readonly property color wireDisconnected: "#6e7681" // 1-bit pin not connected
    readonly property color wireConnected: "white"      // connected, no value yet
    readonly property color wireOff: "gray"             // simulated 0
    readonly property color wireOn: "#2ea043"           // simulated 1
    readonly property color wireUnknown: "#d29922"      // simulated X or Z
    readonly property color wireUnevaluated: "#a371f7"  // preview: value not guaranteed
    readonly property var busColors: ["#2dd4bf", "#60a5fa", "#e879f9", "#fb923c"]  // 2-4, 5-8, 9-16, 17-32 bits
    readonly property color wireOutline: "#14171a"      // the dark edge of wires, arrowheads, junctions, pins
    readonly property real wireOutlineWidth: 1.5        // board units, on each side
    readonly property color dullTone: "#7d838b"         // "not connected" colors are mixed 60% into this

    // ---- text sizes, in pixels at 100% zoom
    readonly property int fontMin: 11      // nothing smaller (tests/qml/tst_look.qml checks every text)
    readonly property int fontSymbol: 16    // zoom bar − / +
    readonly property int fontPanel: 16     // INPUT / OUTPUT panel captions
    readonly property int fontTitle: 13     // section headers, card titles
    readonly property int fontBody: 12      // card text, box titles
    readonly property int fontKey: 12       // button legends (uppercase, bold)
    readonly property int fontSmall: 11     // notes, box pin labels, "+ new", the gate selector's names
    readonly property int fontTiny: 11     // palette tile names, gate names, bus width labels
    readonly property string canvasFontFamily: "sans-serif"   // text painted on canvases

    // ---- buttons: ivory keycaps seen from slightly above (KeyCap.qml; the start menu's keys,
    //      keybutton.cpp, use the same colors with a deeper key)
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

    // ---- INPUT / OUTPUT panels (MetalPanel.qml): a metal plate with toggle switches (SwitchPanel.qml)
    //      or lamps (LampPanel.qml)
    readonly property real panelThickness: 4       // how far a panel stands out of the board
    readonly property color metalLight: "#d6dade"  // plate, top
    readonly property color metalDark: "#a3a9b1"   // plate, bottom
    readonly property color metalSide: "#8b919a"   // the plate's left side
    readonly property color metalBottom: "#6b717a" // the side below the plate
    readonly property color metalEdge: "#2a2e34"   // outlines
    readonly property color metalInk: "#22262c"    // the engraved caption
    readonly property color metalShine: "#b0ffffff" // light on the engraving's lower edge
    readonly property color chromeLight: "#f6f8fa" // levers and INPUT pins: lit side
    readonly property color chromeDark: "#7d848d"  //   shaded side
    readonly property color nutLight: "#5d636c"    // the dark nut a lever comes out of: lit side
    readonly property color nutDark: "#25292f"     //   shaded side
    readonly property color lampOnCore: "#ffe0d2"  // lit lamp glass: hot center
    readonly property color lampOnMid: "#ff3b2b"   //   red
    readonly property color lampOnEdge: "#a80c08"  //   edge
    readonly property color lampDimCore: "#c8453a" // unknown bit (X, Z, not simulated): a dim glow
    readonly property color lampDimEdge: "#5e0f0c"
    readonly property color lampOffCore: "#6e1b18" // dark glass
    readonly property color lampOffEdge: "#2c0605"
    readonly property color lampGlow: "#99ff2a1e"  // light on the plate around a lit lamp
    readonly property color lampGlowDim: "#40ff2a1e" //   around an unknown one
    readonly property color lampShine: "#d0ffffff" // reflection on the glass
    readonly property color recessShadow: "#3b4048" // the hole a lamp sits in: upper-left wall
    readonly property color recessLight: "#eceff2" //   lower-right wall

    // ---- black plastic controls: the gate selector knob (SelectorDial.qml), the scroll wheel
    //      (ScrollWheel.qml) and the zoom fader (Fader.qml)
    readonly property color knobTop: "#2e3034"      // knob / fader cap face, where the light catches it
    readonly property color knobFace: "#111214"     //   toward its edge
    readonly property color knobSide: "#060708"     // the knob's side
    readonly property color wheelLight: "#3b3d42"   // scroll wheel where it faces you
    readonly property color wheelDark: "#08090a"    //   where it turns away, and its ridges
    readonly property color wheelSlot: "#0b0c0d"    // the slot it turns in (and the fader's slot)
    readonly property color faderLine: "#efe7d2"    // the ivory line across the fader cap

    // ---- the wire inspector (Oscilloscope.qml, SegmentDisplay.qml): a green phosphor screen
    readonly property color scopeScreen: "#0a1912"  // the screen's glass
    readonly property color scopeGrid: "#173826"    // its graticule
    readonly property color scopeLit: "#6dff9e"     // a lit segment
    readonly property color scopeUnlit: "#123020"   // an unlit segment, faintly visible
    readonly property color scopeGlow: "#9932ff78"  // the glow round lit segments

    // ---- drawables: which file draws what. Swap one for another file with the same contract
    //      (see the file's header); its look / motion parameters default to the values in this file.
    readonly property url buttonFace: Qt.resolvedUrl("KeyCap.qml")             // every button (KeyButton.qml)
    readonly property url gateSymbol: Qt.resolvedUrl("GateSymbol.qml")         // AND ... BUF
    readonly property url boxSymbol: Qt.resolvedUrl("BoxSymbol.qml")           // adder, mux, flip-flops, custom...
    readonly property url inputSymbol: Qt.resolvedUrl("SwitchPanel.qml")       // INPUT
    readonly property url outputSymbol: Qt.resolvedUrl("LampPanel.qml")        // OUTPUT
    readonly property url displaySymbol: Qt.resolvedUrl("DigitSymbol.qml")     // DISPLAY (8-segment)
    readonly property url terminalSymbol: Qt.resolvedUrl("TerminalSymbol.qml") // the old INPUT / OUTPUT box: point
                                                                               // inputSymbol / outputSymbol here
    readonly property url partSelection: Qt.resolvedUrl("SelectionRing.qml")   // selected part
    readonly property url gridLayer: Qt.resolvedUrl("GridLayer.qml")           // board background
    readonly property url wireLayer: Qt.resolvedUrl("WireLayer.qml")           // wires, junctions, bus labels

    // ---- animation timings, in milliseconds
    readonly property int selectionDashMs: 450   // selection ring: one dash moves by one dash length
    readonly property int keyPressMs: 45         // a button sinks
    readonly property int keyReleaseMs: 150      // and springs back (overshooting a little)
    readonly property int switchFlipMs: 60       // an INPUT switch's lever flips
    readonly property int dialTurnMs: 160        // the gate selector knob turns to a new position
}
