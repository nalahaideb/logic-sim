.pragma library
/**
 * @file parts.js
 * @brief The part catalogue for Sandbox.qml: default settings and the pin layout (core pin order)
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
    case "CUSTOM":   return { name: "" }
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

/**
 * @brief Everything about a part's shape: pins, title and size.
 * @param kind    Part kind ("AND", "ADDER", "CUSTOM", ...).
 * @param params  Its settings; missing ones get defaultParams(kind).
 * @param library Custom circuits (Sandbox.qml customLibrary), for CUSTOM parts.
 * @return <tt>{ ins, outs, title, box, width, height, params }</tt>: pin labels in the core's pin
 *         order, @c box for labelled-box parts, @c terminal for INPUT / OUTPUT, and the merged settings.
 */
function partSpec(kind, params, library)
{
    var p = Object.assign(defaultParams(kind), params || {})
    var ins, outs, title
    switch (kind)
    {
    case "INPUT":
        return { ins: [], outs: ["Y"], title: "", box: false, terminal: true, width: 60, height: 36, params: p }
    case "OUTPUT":
        return { ins: ["A"], outs: [], title: "", box: false, terminal: true, width: 60, height: 36, params: p }
    case "NOT": case "BUF":
        return { ins: ["A"], outs: ["Y"], title: kind, box: false, width: 80, height: 50, params: p }
    case "AND": case "NAND": case "OR": case "NOR": case "XOR": case "XNOR":
        return { ins: ["A", "B"], outs: ["Y"], title: kind, box: false, width: 80, height: 50, params: p }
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
        title = p.name !== "" ? p.name : "?"
        break
    case "LATCH":       // {D, EN} -> {Q, QN}
        ins = ["D", "EN"]
        outs = ["Q", "Q̅"]
        title = "LATCH"
        break
    default:
        return { ins: [], outs: [], title: kind, box: true, width: 100, height: 70, params: p }
    }

    // box size: room for every pin (20px apart) and for both label columns plus the title
    var longest = function(a) { var m = 0; for (var j = 0; j < a.length; ++j) m = Math.max(m, a[j].length); return m }
    var height = Math.max(70, 20 * (Math.max(ins.length, outs.length) + 1))
    var width = Math.max(100, 24 + 7 * longest(ins) + 7 * longest(outs) + 8 * title.length + 20)
    return { ins: ins, outs: outs, title: title, box: true,
             width: Math.ceil(width / 10) * 10, height: Math.ceil(height / 10) * 10, params: p }
}
