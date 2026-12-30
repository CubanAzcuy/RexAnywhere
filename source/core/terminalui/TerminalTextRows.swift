import DataRexApi
import SwiftMultiplatformTerminal

/// A terminal's lines cut to a width: each row is the runs that fit, a long line going on in the next row.
public enum TerminalTextRows {
    /// How many rows `line` takes at `width`.
    public static func count(_ line: TerminalLine, width: Int) -> Int {
        guard width > 0 else { return 1 }
        return max(1, (textWidth(line.text) + width - 1) / width)
    }

    public static func count(_ lines: [TerminalLine], width: Int) -> Int { lines.reduce(0) { $0 + count($1, width: width) } }

    /// The rows of one line.
    public static func rows(_ line: TerminalLine, width: Int) -> [[TerminalRun]] {
        guard width > 0 else { return [[]] }
        var rows: [[TerminalRun]] = [], row: [TerminalRun] = [], used = 0
        for run in line.runs {
            var text = ""
            for character in run.text {
                let cells = textWidth(String(character))
                if used + cells > width, used > 0 {
                    if !text.isEmpty { row.append(TerminalRun(text, run.style)) }
                    rows.append(row)
                    (row, text, used) = ([], "", 0)
                }
                text.append(character)
                used += cells
            }
            if !text.isEmpty { row.append(TerminalRun(text, run.style)) }
        }
        rows.append(row)
        return rows
    }

    /// The last `height` rows of `lines`, after leaving out `back` rows at the end. Only the lines that are needed are cut.
    public static func tail(_ lines: [TerminalLine], width: Int, height: Int, back: Int = 0) -> [[TerminalRun]] {
        guard height > 0 else { return [] }
        var kept: [[TerminalRun]] = [], skip = back
        for line in lines.reversed() {
            var cut = rows(line, width: width)
            if skip >= cut.count { skip -= cut.count; continue }
            if skip > 0 { cut.removeLast(skip); skip = 0 }
            kept.insert(contentsOf: cut, at: 0)
            if kept.count >= height { break }
        }
        return Array(kept.suffix(height))
    }

    /// Without the empty lines at the end, which a terminal with a short text has many of.
    public static func withoutEmptyEnd(_ lines: [TerminalLine]) -> [TerminalLine] {
        var lines = lines
        while let last = lines.last, last.text.allSatisfy(\.isWhitespace) { lines.removeLast() }
        return lines
    }
}
