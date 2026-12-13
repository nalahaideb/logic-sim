import QtQuick

/**
 * @file SegmentDisplay.qml
 * @brief Drawable: text shown as a segment display (lines of fixed-width characters). Digits are plain
 *        7-segment digits; letters that 7 segments can't draw (M, K, V, W, X...) also use the diagonal and
 *        center segments of a 14-segment alphanumeric display. The 7 outer / middle segments of every
 *        character are faintly visible when unlit, like a real display, and lit segments glow.
 *
 * Its size follows the text (implicitWidth / implicitHeight). Unknown characters show as blanks.
 */
Canvas
{
    id: display

    property string text                       // "\n" between lines
    property real charWidth: 11                // one character cell, without the spacing
    property real charHeight: 18
    property real spacing: 4                   // between characters
    property real lineGap: 9                   // between lines
    property real thickness: 2.4               // of a segment
    property real slant: 0.12                  // segment displays lean a little to the right
    property color lit: Theme.scopeLit
    property color unlit: Theme.scopeUnlit
    property color glow: Theme.scopeGlow

    readonly property var lines: text === "" ? [] : text.split("\n")
    readonly property int columns: lines.reduce(function(m, l) { return Math.max(m, l.length) }, 0)

    implicitWidth: Math.ceil(columns * (charWidth + spacing) - spacing + slant * charHeight + thickness) + 2
    implicitHeight: Math.ceil(lines.length * (charHeight + lineGap) - lineGap + thickness) + 2
    onTextChanged: requestPaint()
    onWidthChanged: requestPaint()
    onHeightChanged: requestPaint()

    // segments: a top, b / c right, d bottom, e / f left, g1 / g2 middle halves;
    // 14-segment extras: h / j upper diagonals, i / l center verticals, k / m lower diagonals
    readonly property var font: ({
        "0": "abcdef", "1": "bc", "2": "abdeg", "3": "abcdg", "4": "bcfg", "5": "acdfg", "6": "acdefg",
        "7": "abc", "8": "abcdefg", "9": "abcdfg",
        "A": "abcefg", "B": "abcdil2", "C": "adef", "D": "abcdil", "E": "adefg", "F": "aefg", "G": "acdef2",
        "H": "bcefg", "I": "adil", "J": "bcde", "K": "efjm1", "L": "def", "M": "bcefhj", "N": "bcefhm",
        "O": "abcdef", "P": "abefg", "Q": "abcdefm", "R": "abefgm", "S": "acdfg", "T": "ail", "U": "bcdef",
        "V": "efjk", "W": "bcefkm", "X": "hjkm", "Y": "hjl", "Z": "adjk",
        "-": "g", "=": "dg", "?": "abl2", "+": "gil", "_": "d", "/": "jk", ",": "k", ".": "d", "'": "i"
    })

    /// Segment @p s of a cell at (0, 0) as a line: [x1, y1, x2, y2] (before the slant).
    function segment(s)
    {
        var w = charWidth, h = charHeight, m = h / 2, gap = thickness * 0.8, c = w / 2
        switch (s) {
        case "a": return [gap, 0, w - gap, 0]
        case "b": return [w, gap, w, m - gap]
        case "c": return [w, m + gap, w, h - gap]
        case "d": return [gap, h, w - gap, h]
        case "e": return [0, m + gap, 0, h - gap]
        case "f": return [0, gap, 0, m - gap]
        case "1": return [gap, m, c - gap, m]           // g1
        case "2": return [c + gap, m, w - gap, m]       // g2
        case "h": return [gap * 1.4, gap * 1.4, c - gap, m - gap * 1.4]
        case "i": return [c, gap * 1.2, c, m - gap]
        case "j": return [w - gap * 1.4, gap * 1.4, c + gap, m - gap * 1.4]
        case "k": return [c - gap, m + gap * 1.4, gap * 1.4, h - gap * 1.4]
        case "l": return [c, m + gap, c, h - gap * 1.2]
        case "m": return [c + gap, m + gap * 1.4, w - gap * 1.4, h - gap * 1.4]
        }
        return null
    }

    /// The segments a character lights ("g" = both middle halves).
    function segmentsOf(ch)
    {
        var code = font[ch.toUpperCase()] || ""
        return code.replace("g", "12").split("")
    }

    onPaint:
    {
        var ctx = getContext("2d")
        ctx.reset()
        ctx.lineCap = "round"
        ctx.lineWidth = thickness
        var ghosts = "abcdef12".split("")
        function stroke(x0, y0, s) {
            var p = segment(s)
            if (!p)
                return
            // lean: the top of a cell is further right than its bottom
            ctx.beginPath()
            ctx.moveTo(x0 + p[0] + slant * (charHeight - p[1]), y0 + p[1])
            ctx.lineTo(x0 + p[2] + slant * (charHeight - p[3]), y0 + p[3])
            ctx.stroke()
        }
        for (var pass = 0; pass < 2; ++pass) {
            // first every unlit outline, then the lit segments with their glow on top
            ctx.strokeStyle = pass === 0 ? unlit : lit
            ctx.shadowColor = glow
            ctx.shadowBlur = pass === 0 ? 0 : 6
            for (var r = 0; r < lines.length; ++r)
                for (var col = 0; col < (pass === 0 ? columns : lines[r].length); ++col) {
                    var x0 = 1 + thickness / 2 + col * (charWidth + spacing)
                    var y0 = 1 + thickness / 2 + r * (charHeight + lineGap)
                    var segs = pass === 0 ? ghosts : segmentsOf(lines[r].charAt(col))
                    for (var k = 0; k < segs.length; ++k)
                        stroke(x0, y0, segs[k])
                }
        }
    }
}
