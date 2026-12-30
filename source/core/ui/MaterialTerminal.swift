import DataRexApi

// What Android's Material screens decide about a terminal that is not drawing: colours that can be read on its dark background, lines that
// fit a phone, and the order of the keys. Plain Swift, so the logic tests compile it.

public let materialTerminalBackground: UInt32 = 0x0E1116
public let materialTerminalText: UInt32 = 0xE6E6E6

/// How light a 0xRRGGBB colour is to the eye, 0 to 1 (gamma taken as 2, near enough to tell what can be read).
private func materialLuminance(_ color: UInt32) -> Double {
    let red = Double(color >> 16 & 0xFF) / 255, green = Double(color >> 8 & 0xFF) / 255, blue = Double(color & 0xFF) / 255
    return 0.2126 * red * red + 0.7152 * green * green + 0.0722 * blue * blue
}

/// From 1 (the same) to 21 (black on white).
public func materialContrast(_ first: UInt32, _ second: UInt32) -> Double {
    let a = materialLuminance(first), b = materialLuminance(second)
    return (max(a, b) + 0.05) / (min(a, b) + 0.05)
}

private func materialMix(_ color: UInt32, _ target: UInt32, _ part: Double) -> UInt32 {
    var result: UInt32 = 0
    for shift in [16, 8, 0] {
        let from = Double(color >> shift & 0xFF), to = Double(target >> shift & 0xFF)
        result |= UInt32((from + (to - from) * part).rounded()) << shift
    }
    return result
}

/// `color`, moved towards white (or black on a light background) only as far as it takes to be read on `background`.
public func materialReadable(_ color: UInt32, on background: UInt32, atLeast ratio: Double = 4.5) -> UInt32 {
    if materialContrast(color, background) >= ratio { return color }
    let target: UInt32 = materialContrast(0xFFFFFF, background) >= materialContrast(0x000000, background) ? 0xFFFFFF : 0x000000
    for step in 1 ... 10 {
        let mixed = materialMix(color, target, Double(step) / 10)
        if materialContrast(mixed, background) >= ratio { return mixed }
    }
    return target
}

/// The colours a run is drawn with; `background` is nil for the screen's own.
public struct MaterialRunColors: Equatable {
    public var foreground: UInt32
    public var background: UInt32?
    /// Less than 1 for dim text.
    public var opacity: Double
}

public func materialColors(_ style: TerminalStyle) -> MaterialRunColors {
    var foreground = style.foreground?.hex ?? materialTerminalText
    var background = style.background?.hex
    if style.isInverse { (foreground, background) = (background ?? materialTerminalBackground, foreground) }
    return MaterialRunColors(foreground: materialReadable(foreground, on: background ?? materialTerminalBackground), background: background,
                             opacity: style.isDim ? 0.65 : 1)
}

private let materialRules: Set<Character> = ["─", "━", "═", "╌", "╍", "┄", "┈", "-"]
private let materialEdges: Set<Character> = ["│", "┃", "║", "╮", "╯", "┐", "┘", "|"]

/// For a screen that wraps at `columns`: what only pads a line or draws a rule across the server's wider terminal is shortened, so that
/// it does not turn into empty or broken lines. Words are never cut.
public func materialFit(_ screen: TerminalScreen, columns: Int) -> TerminalScreen {
    guard columns > 8 else { return screen }
    return TerminalScreen(lines: screen.lines.map { materialFit($0, columns: columns) })
}

private func materialFit(_ line: TerminalLine, columns: Int) -> TerminalLine {
    guard line.text.count > columns else { return line }
    var cells = line.runs.flatMap { run in run.text.map { (character: $0, style: run.style) } }
    // Spaces at the end, kept by the parser for their background.
    while cells.count > columns, cells.last?.character == " " { cells.removeLast() }
    let visible = cells.filter { $0.character != " " }
    if cells.count > columns, !visible.isEmpty, visible.filter({ materialRules.contains($0.character) }).count * 10 >= visible.count * 7 {
        var index = cells.count - 1
        while cells.count > columns, index >= 0 {
            if materialRules.contains(cells[index].character) { cells.remove(at: index) }
            index -= 1
        }
    }
    // The empty room before the right edge of a box.
    if cells.count > columns, let edge = cells.last, materialEdges.contains(edge.character) {
        while cells.count > columns, cells.count > 2, cells[cells.count - 2].character == " ", cells[cells.count - 3].character == " " {
            cells.remove(at: cells.count - 2)
        }
    }
    var runs: [TerminalRun] = []
    for cell in cells {
        if runs.last?.style == cell.style { runs[runs.count - 1].text.append(cell.character) }
        else { runs.append(TerminalRun(String(cell.character), cell.style)) }
    }
    return TerminalLine(runs)
}

/// Signs that are drawn each in a cell of its own: horizontal arrows and their kind, which touch where two stand side by side, or where
/// the phone's own font draws them wider than a letter.
public func materialIsCellSign(_ character: Character) -> Bool {
    character.unicodeScalars.first.map { (0x2190...0x21FF).contains($0.value) } ?? false
}

/// `text` cut so that each cell sign stands alone.
public func materialCellPieces(_ text: String) -> [String] {
    var pieces: [String] = [], plain = ""
    for character in text {
        if materialIsCellSign(character) {
            if !plain.isEmpty { pieces.append(plain) }
            pieces.append(String(character))
            plain = ""
        } else {
            plain.append(character)
        }
    }
    if !plain.isEmpty { pieces.append(plain) }
    return pieces
}

/// How a sign `advance` wide goes into a `cell` (both in the same unit): narrowed to fit, with air left at its sides, and the room after it
/// that makes it exactly one cell.
public func materialCellFit(advance: Double, cell: Double) -> (scaleX: Double, spacing: Double) {
    guard advance > 0, cell > 0 else { return (1, 0) }
    let scale = min(1, cell / advance) * 0.82
    return (scale, cell - advance * scale)
}

/// Signs that Android would draw as coloured emoji, or wider than a letter, as text: some are asked for as text, and those the terminal's
/// font has no glyph for are swapped for their like, which keeps the columns. `❯` is in the font, but as a short heavy stroke that reads
/// as a bracket.
public func materialPlainSymbols(_ text: String) -> String {
    let symbols: Set<Unicode.Scalar> = ["⚠", "▶", "◀", "❓", "❗", "✨"]
    let likes: [Unicode.Scalar: Unicode.Scalar] = ["⏺": "●", "⏵": "▸", "⏸": "‖", "⏹": "■", "❯": ">", "⎿": "└",
                                                   "✳": "✶", "✴": "✶", "✻": "✶", "✽": "✶", "❇": "✶", "✢": "+", "∗": "*",
                                                   "✔": "✓", "✖": "✗", "✘": "✗", "☐": "□", "☒": "■", "☑": "■"]
    guard text.unicodeScalars.contains(where: { symbols.contains($0) || likes[$0] != nil }) else { return text }
    var result = String.UnicodeScalarView()
    for scalar in text.unicodeScalars {
        result.append(likes[scalar] ?? scalar)
        if symbols.contains(scalar) { result.append("\u{FE0E}") }
    }
    return String(result)
}

private let materialFirstKeys: [TerminalKey] = [TerminalKey(.escape), TerminalKey(.tab), TerminalKey("c"), TerminalKey("d"), TerminalKey(.left), TerminalKey(.down),
                                                TerminalKey(.up), TerminalKey(.right), TerminalKey(.enter)]

/// The row that is always there: the keys an agent asks for most first, then the rest as they come.
public func materialKeyRow(_ keys: [TerminalKey]) -> [TerminalKey] {
    materialFirstKeys.filter(keys.contains) + keys.filter { !materialFirstKeys.contains($0) }
}

/// All keys in rows of five, the arrows as an inverted T. A nil is a gap.
public func materialKeyGrid(_ keys: [TerminalKey]) -> [[TerminalKey?]] {
    let places: [[TerminalKey]] = [[TerminalKey(.escape), TerminalKey(.tab), TerminalKey(.up), TerminalKey(.tab, shift: true), TerminalKey(.backspace)],
                                   [TerminalKey("c"), TerminalKey(.left), TerminalKey(.down), TerminalKey(.right), TerminalKey(.enter)]]
    var rows: [[TerminalKey?]] = places.map { row in row.map { keys.contains($0) ? $0 : nil } }
    var rest = keys.filter { key in !places.contains { $0.contains(key) } }
    while !rest.isEmpty {
        let row: [TerminalKey?] = Array(rest.prefix(5))
        rows.append(row + Array(repeating: nil, count: 5 - row.count))
        rest.removeFirst(min(5, rest.count))
    }
    return rows.filter { $0.contains { $0 != nil } }
}

/// In words a phone's owner reads at once.
public func materialKeyLabel(_ key: TerminalKey) -> String {
    if case .character(let character) = key.key, key.ctrl, !key.alt { return "Ctrl-" + String(character).uppercased() }
    if case .named(.enter) = key.key, !key.ctrl, !key.alt, !key.shift { return "Enter" }
    return key.label
}

/// What a field has told the app and not yet heard back. The app's text comes back late when typing is fast, and writing it into the
/// field then would take back letters and move the cursor.
public struct MaterialEchoes {
    private var sent: [String] = []

    public init() {}

    public mutating func tell(_ text: String) { sent.append(text) }

    /// Whether `value` is something else's doing, such as a chip or a sent reply, and so belongs in the field.
    public mutating func isNews(_ value: String) -> Bool {
        if let index = sent.firstIndex(of: value) {
            sent.removeSubrange(...index)
            return false
        }
        sent = []
        return true
    }
}
