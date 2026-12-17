.pragma library
/**
 * @file parts.js
 * @brief The part catalog for Sandbox.qml: default settings and the pin layout (core pin order)
 *        of every placeable kind. Pure functions; custom circuits come from the library passed in.
 */

/// Default settings of a part kind (empty for kinds without settings).
function defaultParams(kind)
{
    switch (kind)
    {
    case "ADDER":    return { size: 1 }
    case "MUX":      return { width: 2, bits: 1 }
    case "SHIFTER":  return { op: "SLL", size: 4 }
    case "REGISTER": return { size: 4, falling: false }
    case "CLOCK":    return { halfPeriod: 10 }
    case "CUSTOM":   return { name: "" }
    case "INPUT": case "OUTPUT":
        return { bits: 1 }
    case "SPLITTER": case "MERGER":
        return { bits: 8 }
    case "DFF": case "TFF": case "JKFF": case "SRFF":
        return { falling: false, setReset: false }
    default:         return {}
    }
}

/// Smallest k with 2^k >= n: select / shift-amount lines, as in Mux.h / Shifter.h.
function selectBits(n)
{
    var k = 0
    while ((1 << k) < n)
        ++k
    return k
}

/// [prefix + "0", ..., prefix + (n - 1)] (pin labels).
function numbered(prefix, n)
{
    var a = []
    for (var i = 0; i < n; ++i)
        a.push(prefix + i)
    return a
}

/// Layout of an INPUT / OUTPUT panel: one switch / lamp per bit in columns of 8, least significant bit
/// at the top of the left column, under a strip for the caption. Room is kept on the left and bottom for
/// the panel's sides (MetalPanel.qml draws them there).
var BIT_PANEL = { caption: 24, pitch: 24, column: 29, perColumn: 8, pad: 7, bottom: 6, side: 4,
                     minWidth: 72, busMinWidth: 96, digitWidth: 10 }   // room for the caption (Theme.fontPanel)

/**
 * @brief Gives an INPUT / OUTPUT spec its panel: size, and where each bit's switch / lamp is.
 * @return @p spec with @c cells (center of bit k's switch / lamp, part coordinates) and @c cellSize (the
 *         area around a center that belongs to that bit: what a double-click on an INPUT flips).
 */
function bitPanel(spec, bits)
{
    var L = BIT_PANEL
    var columns = Math.ceil(bits / L.perColumn), rows = Math.min(bits, L.perColumn)
    var digits = String(Math.pow(2, bits) - 1).length
    var caption = bits === 1 ? L.minWidth : Math.max(L.busMinWidth, L.minWidth + L.digitWidth * digits)
    spec.width = Math.max(caption, columns * L.column + 2 * L.pad) + L.side
    spec.height = L.caption + rows * L.pitch + L.bottom + L.side
    var left = L.side + (spec.width - L.side - columns * L.column) / 2
    spec.cells = []
    for (var k = 0; k < bits; ++k)
        spec.cells.push({ x: left + (Math.floor(k / L.perColumn) + 0.5) * L.column,
                             y: L.caption + (k % L.perColumn + 0.5) * L.pitch })
    spec.cellSize = { width: L.column, height: L.pitch }
    return spec
}

/**
 * @brief Everything about a part's shape: pins, title and size.
 * @param kind    Part kind ("AND", "ADDER", "CUSTOM", ...).
 * @param params  Its settings; missing ones get defaultParams(kind).
 * @param library Custom circuits (Sandbox.qml customLibrary), for CUSTOM parts.
 * @return <tt>{ ins, outs, inWidths, outWidths, title, box, width, height, params }</tt>: pin labels in
 *         the core's pin order and each pin's width in bits (1 except INPUT / OUTPUT / SPLITTER / MERGER buses and
 *         custom bus ports), @c box for labeled-box parts, @c terminal for INPUT / OUTPUT, and the merged settings.
 *         INPUT / OUTPUT also have @c cells and @c cellSize (bitPanel()).
 */
function partSpec(kind, params, library)
{
    var p = Object.assign(defaultParams(kind), params || {})
    var ins, outs, title, inWidths, outWidths
    var pitch = (kind === "SPLITTER" || kind === "MERGER") ? 14 : 20       // vertical distance between pins
    switch (kind)
    {
    case "INPUT": case "OUTPUT":
        // one pin, p.bits wide; wider box for the decimal value of a bus
        var digits = String(Math.pow(2, p.bits) - 1).length
        var terminal = { ins: kind === "OUTPUT" ? ["A"] : [], outs: kind === "INPUT" ? ["Y"] : [],
                         inWidths: kind === "OUTPUT" ? [p.bits] : [], outWidths: kind === "INPUT" ? [p.bits] : [],
                         title: "", box: false, terminal: true,
                         width: p.bits === 1 ? 60 : Math.max(80, 60 + 8 * digits), height: 36, params: p }
        return bitPanel(terminal, p.bits)
    case "NOT": case "BUF":
        return { ins: ["A"], outs: ["Y"], inWidths: [1], outWidths: [1], title: kind, box: false, width: 110, height: 50, params: p }
    case "AND": case "NAND": case "OR": case "NOR": case "XOR": case "XNOR":
        return { ins: ["A", "B"], outs: ["Y"], inWidths: [1, 1], outWidths: [1], title: kind, box: false, width: 110, height: 50, params: p }
    case "ADDER":       // {A0..An-1, B0..Bn-1, CIN} -> {S0..Sn-1, COUT}
        ins = numbered("A", p.size).concat(numbered("B", p.size), ["CIN"])
        outs = numbered("S", p.size).concat(["COUT"])
        title = "ADDER " + p.size + "b"
        break
    case "MUX":         // {D0[..], D1[..], ..., S0..Sk-1} -> {Y0..Yb-1}
        ins = []
        for (var i = 0; i < p.width; ++i)
        {
            if (p.bits === 1)
                ins.push("D" + i)
            else
                for (var b = 0; b < p.bits; ++b)
                    ins.push("D" + i + "." + b)
        }
        ins = ins.concat(numbered("S", selectBits(p.width)))
        outs = p.bits === 1 ? ["Y"] : numbered("Y", p.bits)
        title = "MUX " + p.width + ":1"
        break
    case "SHIFTER":     // {D0..Dn-1, S0..Sk-1} -> {Y0..Yn-1}
        ins = numbered("D", p.size).concat(numbered("S", selectBits(p.size)))
        outs = numbered("Y", p.size)
        title = p.op + " " + p.size + "b"
        break
    case "REGISTER":    // {D0..Dn-1, CLK, EN, RESET, OE} -> {Q0..Qn-1}
        ins = numbered("D", p.size).concat(["CLK", "EN", "RESET", "OE"])
        outs = numbered("Q", p.size)
        title = "REG " + p.size + "b"
        break
    case "DFF": case "TFF": case "JKFF": case "SRFF":   // {data.., CLK, SET, RESET} -> {Q, QN}
        ins = (kind === "DFF" ? ["D"] : kind === "TFF" ? ["T"] : kind === "JKFF" ? ["J", "K"] : ["S", "R"])
              .concat(["CLK"], p.setReset ? ["SET", "RESET"] : [])
        outs = ["Q", "Q̅"]
        title = kind === "DFF" ? "D FF" : kind === "TFF" ? "T FF" : kind === "JKFF" ? "JK FF" : "SR FF"
        break
    case "CUSTOM":      // ports of the saved circuit, in pin order (from the custom library passed in)
        var def = library ? library[p.name] : undefined
        ins = def ? def.inputs.slice() : []
        outs = def ? def.outputs.slice() : []
        if (def && def.inputWidths)
            inWidths = def.inputWidths.slice()
        if (def && def.outputWidths)
            outWidths = def.outputWidths.slice()
        title = p.name !== "" ? p.name : "?"
        break
    case "SPLITTER":    // bus D (p.bits wide) <-> D0..D(n-1): only joins nets, no simulator part
        ins = ["D"]
        inWidths = [p.bits]
        outs = numbered("D", p.bits)
        title = "SPLIT " + p.bits
        break
    case "MERGER":      // D0..D(n-1) -> bus D (p.bits wide): the splitter's mirror image, also only joins nets
        ins = numbered("D", p.bits)
        outs = ["D"]
        outWidths = [p.bits]
        title = "MERGE " + p.bits
        break
    case "CLOCK":       // {} -> {CLK}: a square wave, halfPeriod ticks LOW, then HIGH, ... (Clock.h)
        ins = []
        outs = ["CLK"]
        title = "CLOCK"
        break
    case "LATCH":       // {D, EN} -> {Q, QN}
        ins = ["D", "EN"]
        outs = ["Q", "Q̅"]
        title = "LATCH"
        break
    case "DISPLAY":     // one 8-bit pin, least significant first: bit 0 = A ... bit 6 = G, bit 7 = DP
                        // (the core's pin order, SegmentDisplay.h); no outputs
        return { ins: ["SEG"], outs: [], inWidths: [8], outWidths: [], title: "", box: false,
                 width: 80, height: 110, params: p }
    default:
        return { ins: [], outs: [], inWidths: [], outWidths: [], title: kind, box: true, width: 100, height: 70, params: p }
    }

    // box size: room for every pin (`pitch` apart), both label columns and the title, plus the copper
    // traces (10 px each side) between the pins and the block (BoxSymbol.qml)
    var longest = function(a) { var m = 0; for (var j = 0; j < a.length; ++j) m = Math.max(m, a[j].length); return m }
    var height = Math.max(70, pitch * (Math.max(ins.length, outs.length) + 1))
    var width = Math.max(120, 24 + 7 * longest(ins) + 7 * longest(outs) + 8 * title.length + 40)
    // pins on one side only (a clock): the title is still centered, so keep the label column's room
    // on the empty side too
    if (ins.length === 0 || outs.length === 0)
        width = Math.max(width, 2 * (30 + 7 * Math.max(longest(ins), longest(outs))) + 8 * title.length)
    return { ins: ins, outs: outs, title: title, box: true,
             inWidths: inWidths || ins.map(function() { return 1 }),
             outWidths: outWidths || outs.map(function() { return 1 }),
             width: Math.ceil(width / 10) * 10, height: Math.ceil(height / 10) * 10, params: p }
}

// ---------------------------------------------------------------------------
// Display helpers (hover info window)
// ---------------------------------------------------------------------------

/**
 * @brief One line on what a complex part does, with its settings.
 * @param kind    Part kind.
 * @param params  Its settings (missing ones get defaultParams(kind)).
 * @param library Custom circuits, for CUSTOM parts.
 * @return The description; empty for kinds without one (simple gates, INPUT, OUTPUT).
 */
function describe(kind, params, library)
{
    var p = Object.assign(defaultParams(kind), params || {})
    var edge = (p.falling ? "falling" : "rising") + " clock edge"
    var setReset = p.setReset ? "; SET / RESET force Q at once" : ""
    switch (kind)
    {
    case "ADDER":    return p.size + "-bit adder: S = A + B + CIN, COUT = carry out"
    case "MUX":      return p.width + ":1 mux, " + p.bits + (p.bits === 1 ? " bit" : " bits") + " wide: Y = D[S]"
    case "SHIFTER":
        var ops = { SLL: "shift left (zeros in)", SRL: "shift right (zeros in)",
                    SRA: "shift right arithmetic (sign kept)", ROL: "rotate left", ROR: "rotate right" }
        return p.op + ": " + ops[p.op] + " of D by S, " + p.size + " bits"
    case "REGISTER": return p.size + "-bit register: loads D on the " + edge + " while EN; RESET clears; OE off releases Q"
    case "DFF":      return "D flip-flop: Q = D on the " + edge + setReset
    case "TFF":      return "T flip-flop: Q toggles on the " + edge + " while T = 1" + setReset
    case "JKFF":     return "JK flip-flop on the " + edge + ": J sets, K resets, both toggle" + setReset
    case "SRFF":     return "SR flip-flop on the " + edge + ": S sets, R resets" + setReset
    case "LATCH":    return "D latch: Q follows D while EN = 1, holds otherwise"
    case "CLOCK":    return "Clock: a square wave on CLK, starting low and switching every " + p.halfPeriod
                            + (p.halfPeriod === 1 ? " tick" : " ticks") + "; never settles, so step mode shows it tick"
    case "SPLITTER": return p.bits + "-bit bus D \u2194 single bits D0 (least significant) \u2026 D" + (p.bits - 1)
                            + "; works both ways (split or join)"
    case "MERGER":   return "single bits D0 (least significant) \u2026 D" + (p.bits - 1) + " \u2192 " + p.bits
                            + "-bit bus D; works both ways (join or split)"
    case "CUSTOM":
        var def = library ? library[p.name] : undefined
        return def ? "Custom circuit: " + def.inputs.join(", ") + " → " + def.outputs.join(", ")
                   : "Custom circuit (not in the library)"
    default:         return ""
    }
}

/**
 * @brief What a custom circuit contains, as counts: "2 × half_adder, 1 × OR".
 * @return Most frequent first; empty if the library doesn't list its parts.
 */
function contentsOf(name, library)
{
    var parts = library && library[name] ? library[name].parts : undefined
    if (!parts)
        return ""
    var names = Object.keys(parts)
    names.sort(function(a, b) { return parts[b] - parts[a] || (a < b ? -1 : a > b ? 1 : 0) })
    return names.map(function(n) { return parts[n] + " × " + n }).join(", ")
}

/**
 * @brief A net value for display. Ready for multi-bit wires.
 * @param v One bit ("0", "1", "X", "Z", "?"), a bit string ("1011", MSB first) or an array of bits.
 * @return The bit as is; several bits as <tt>0b1011 = 11 (0xB)</tt>, or just <tt>0b1?11</tt> when
 *         not every bit is 0 / 1; "—" when there is no value.
 */
function formatValue(v)
{
    if (v === undefined || v === null || v === "")
        return "—"
    var bits = Array.isArray(v) ? v.map(String) : String(v).split("")
    if (bits.length === 1)
        return bits[0]
    var text = "0b" + bits.join("")
    if (bits.some(function(b) { return b !== "0" && b !== "1" }))
        return text
    var n = parseInt(bits.join(""), 2)
    return text + " = " + n + " (0x" + n.toString(16).toUpperCase() + ")"
}
