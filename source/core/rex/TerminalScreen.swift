/// A colour as a terminal program says it: one of the 256 numbered ones, or any colour.
public enum TerminalColor: Hashable, Sendable, Codable {
    case palette(UInt8), rgb(UInt8, UInt8, UInt8)

    /// 0xRRGGBB. 0–15 are a set for a dark background, 16–231 xterm's colour cube, 232–255 its grey ramp.
    public var hex: UInt32 {
        switch self {
        case .rgb(let red, let green, let blue): return UInt32(red) << 16 | UInt32(green) << 8 | UInt32(blue)
        case .palette(let number):
            let number = Int(number)
            if number < 16 { return Self.first[number] }
            if number >= 232 { return UInt32(8 + 10 * (number - 232)) * 0x010101 }
            let cube = number - 16
            return Self.levels[cube / 36] << 16 | Self.levels[cube / 6 % 6] << 8 | Self.levels[cube % 6]
        }
    }

    private static let levels: [UInt32] = [0, 95, 135, 175, 215, 255]
    private static let first: [UInt32] = [0x2E323C, 0xF07178, 0x8FD97C, 0xE8C46A, 0x6CA8F5, 0xC792EA, 0x5FD3D0, 0xC9CDD6,
                                          0x666C7A, 0xFF8B92, 0xA9EE95, 0xFFDA85, 0x8CC0FF, 0xDDACFA, 0x7FEBE8, 0xF5F7FA]
}

/// The colours of the server's theme, as `format` with `extra_palette` says them (OSC 4, and OSC 10 and 11 where given).
public struct TerminalPalette: Hashable, Sendable, Codable {
    /// 0xRRGGBB by number; a number that isn't here keeps the usual colour.
    public var colors: [UInt8: UInt32]
    public var foreground: UInt32?, background: UInt32?

    public init(colors: [UInt8: UInt32] = [:], foreground: UInt32? = nil, background: UInt32? = nil) {
        self.colors = colors
        self.foreground = foreground
        self.background = background
    }

    /// The colour of plain text. Rex sends no OSC 10 or 11: it makes its 256 colours from the theme, so that the first of the cube (16) is
    /// the ground and the last (231) the text.
    public var textColor: UInt32? { foreground ?? (colors[16] != nil ? colors[231] : nil) }
    public var groundColor: UInt32? { background ?? (colors[231] != nil ? colors[16] : nil) }
    public var isEmpty: Bool { colors.isEmpty && foreground == nil && background == nil }
    /// What a terminal has that no Rex app has given a theme: white on black. The app's own colours serve it better.
    public var isUnthemed: Bool { colors[16] == 0x000000 && colors[231] == 0xFFFFFF && foreground == nil && background == nil }
}

public extension TerminalColor {
    /// As `hex`, with the numbered colours of the theme where it has them.
    func hex(in palette: TerminalPalette?) -> UInt32 {
        if case .palette(let number) = self, let themed = palette?.colors[number] { return themed }
        return hex
    }
}

public struct TerminalStyle: Hashable, Sendable, Codable {
    /// Nil for the screen's own colour.
    public var foreground: TerminalColor?, background: TerminalColor?
    public var isBold, isDim, isItalic, isUnderlined, isStruck, isInverse: Bool

    public init(foreground: TerminalColor? = nil, background: TerminalColor? = nil, isBold: Bool = false, isDim: Bool = false, isItalic: Bool = false,
                isUnderlined: Bool = false, isStruck: Bool = false, isInverse: Bool = false) {
        self.foreground = foreground
        self.background = background
        self.isBold = isBold
        self.isDim = isDim
        self.isItalic = isItalic
        self.isUnderlined = isUnderlined
        self.isStruck = isStruck
        self.isInverse = isInverse
    }

    public static let plain = TerminalStyle()

    /// Whether a space in this style can be seen.
    var marksSpaces: Bool { background != nil || isInverse || isUnderlined || isStruck }
}

/// A piece of a line with one style.
public struct TerminalRun: Hashable, Sendable, Codable {
    public var text: String
    public var style: TerminalStyle

    public init(_ text: String, _ style: TerminalStyle = .plain) {
        self.text = text
        self.style = style
    }
}

public struct TerminalLine: Hashable, Sendable, Codable {
    public var runs: [TerminalRun]
    public var text: String { runs.map(\.text).joined() }

    public init(_ runs: [TerminalRun] = []) { self.runs = runs }
}

/// What a terminal shows, with its styles.
public struct TerminalScreen: Hashable, Sendable, Codable {
    public var lines: [TerminalLine]
    /// Nil where the server didn't say.
    public var palette: TerminalPalette?
    /// How many bytes of the server's text come before the first line; 0 when this is all of it.
    public var start = 0

    public static let empty = TerminalScreen()

    public init(lines: [TerminalLine] = [], palette: TerminalPalette? = nil, start: Int = 0) {
        self.lines = lines
        self.palette = palette
        self.start = start
    }

    /// From text with escape sequences, as Rex's `format` gives it with `vt`. Styles (SGR) and the palette (OSC 4, 10, 11) are kept and
    /// "cursor forward" becomes spaces; every other sequence is skipped. Spaces at the end of a line that can't be seen, and empty lines at the end, are dropped.
    public init(vt: String) {
        var parser = VTParser(vt)
        lines = parser.parse()
        palette = parser.palette.isEmpty || parser.palette.isUnthemed ? nil : parser.palette
    }

    /// One plain run for each line.
    public init(plain: String) {
        var parts = plain.split(separator: "\n", omittingEmptySubsequences: false)
        while parts.last?.isEmpty == true { parts.removeLast() }
        lines = parts.map { TerminalLine($0.isEmpty ? [] : [TerminalRun(String($0))]) }
    }

    /// Without any styles.
    public var text: String { lines.map(\.text).joined(separator: "\n") }
    public var isEmpty: Bool { lines.allSatisfy(\.runs.isEmpty) }

    /// The last `count` lines.
    public func last(_ count: Int) -> TerminalScreen { TerminalScreen(lines: Array(lines.suffix(max(0, count))), palette: palette) }
}

/// What the page asks the terminal's list to do; the number tells one asking from the next.
public struct TerminalCommand: Hashable, Sendable {
    public enum Kind: Hashable, Sendable {
        /// A page towards older text, towards newer text, and to the newest.
        case pageUp, pageDown, end
    }
    public var number: Int
    public var kind: Kind

    public init(number: Int, kind: Kind) {
        self.number = number
        self.kind = kind
    }
}

/// Reads scalar by scalar, as "\r\n" is a single `Character` in Swift.
private struct VTParser {
    private let input: [Unicode.Scalar]
    private var index = 0
    private var lines: [TerminalLine] = []
    private var runs: [TerminalRun] = []
    private var pending = String.UnicodeScalarView()
    private var pendingStyle = TerminalStyle.plain
    private var style = TerminalStyle.plain
    private(set) var palette = TerminalPalette()

    init(_ text: String) { input = Array(text.unicodeScalars) }

    mutating func parse() -> [TerminalLine] {
        while let scalar = next() {
            switch scalar.value {
            case 0x1B: escape()
            case 0x0A: endLine()
            case 0x09: write(scalar, style)
            case 0x00 ..< 0x20, 0x7F ..< 0xA0: break
            default: write(scalar, style)
            }
        }
        endLine()
        while lines.last?.runs.isEmpty == true { lines.removeLast() }
        return lines
    }

    private mutating func next() -> Unicode.Scalar? {
        guard index < input.count else { return nil }
        defer { index += 1 }
        return input[index]
    }

    /// The next scalar if it is in `range`.
    private mutating func next(in range: ClosedRange<UInt32>) -> Unicode.Scalar? {
        guard index < input.count, range.contains(input[index].value) else { return nil }
        return next()
    }

    private mutating func write(_ scalar: Unicode.Scalar, _ style: TerminalStyle) {
        if style != pendingStyle {
            flush()
            pendingStyle = style
        }
        pending.append(scalar)
    }

    private mutating func flush() {
        guard !pending.isEmpty else { return }
        if runs.last?.style == pendingStyle { runs[runs.count - 1].text.unicodeScalars.append(contentsOf: pending) }
        else { runs.append(TerminalRun(String(pending), pendingStyle)) }
        pending = String.UnicodeScalarView()
    }

    private mutating func endLine() {
        flush()
        while let last = runs.last, !last.style.marksSpaces {
            var text = last.text.unicodeScalars
            while text.last == " " || text.last == "\t" { text.removeLast() }
            if text.isEmpty {
                runs.removeLast()
            } else {
                runs[runs.count - 1].text = String(text)
                break
            }
        }
        lines.append(TerminalLine(runs))
        runs = []
    }

    /// What follows ESC. A sequence that is cut off or broken ends there, and what broke it is read as usual.
    private mutating func escape() {
        guard index < input.count else { return }
        switch input[index] {
        case "[":
            index += 1
            controlSequence()
        case "]":
            index += 1
            let start = index
            skipString()
            readColors(input[start ..< index])
        case "P", "X", "^", "_":
            index += 1
            skipString()
        default:
            while next(in: 0x20 ... 0x2F) != nil {}
            _ = next(in: 0x30 ... 0x7E)
        }
    }

    private mutating func controlSequence() {
        var parameters = "", isPlain = true
        while let scalar = next(in: 0x30 ... 0x3F) {
            parameters.unicodeScalars.append(scalar)
            if scalar.value > 0x3B { isPlain = false }              // < = > ? start a private sequence
        }
        while next(in: 0x20 ... 0x2F) != nil { isPlain = false }
        guard let final = next(in: 0x40 ... 0x7E), isPlain else { return }
        switch final {
        case "m": select(parameters)
        case "C":
            for _ in 0 ..< min(max(Int(parameters) ?? 1, 1), 1000) { write(" ", .plain) }
        default: break
        }
    }

    /// OSC and its like: up to BEL or ESC \.
    private mutating func skipString() {
        while index < input.count {
            switch input[index].value {
            case 0x07: index += 1; return
            case 0x1B:
                if index + 1 < input.count, input[index + 1] == "\\" { index += 2 }
                return
            case 0x0A: return
            default: index += 1
            }
        }
    }

    /// `4;<number>;<colour>` sets a numbered colour, `10;<colour>` the text's and `11;<colour>` the ground's. Other strings are nothing to us.
    private mutating func readColors(_ string: ArraySlice<Unicode.Scalar>) {
        var text = String.UnicodeScalarView()
        for scalar in string {
            if scalar.value == 0x07 || scalar.value == 0x1B || scalar.value == 0x0A { break }
            text.append(scalar)
        }
        let parts = String(text).split(separator: ";", omittingEmptySubsequences: false)
        guard let first = parts.first else { return }
        switch first {
        case "4" where parts.count >= 3:
            for at in stride(from: 1, to: parts.count - 1, by: 2) {
                if let number = UInt8(parts[at]), let color = Self.spec(parts[at + 1]) { palette.colors[number] = color }
            }
        case "10" where parts.count >= 2: palette.foreground = Self.spec(parts[1]) ?? palette.foreground
        case "11" where parts.count >= 2: palette.background = Self.spec(parts[1]) ?? palette.background
        default: break
        }
    }

    /// `rgb:17/20/2a` (one to four digits a part) or `#17202a`.
    private static func spec(_ text: Substring) -> UInt32? {
        if text.hasPrefix("#") { return text.count == 7 ? UInt32(text.dropFirst(), radix: 16) : nil }
        guard text.hasPrefix("rgb:") else { return nil }
        let parts = text.dropFirst(4).split(separator: "/", omittingEmptySubsequences: false)
        guard parts.count == 3 else { return nil }
        var color: UInt32 = 0
        for part in parts {
            guard (1 ... 4).contains(part.count), let value = UInt32(part, radix: 16) else { return nil }
            let most = UInt32(1) << UInt32(4 * part.count) - 1
            color = color << 8 | (value * 255 + most / 2) / most
        }
        return color
    }

    /// Select Graphic Rendition: `1;38;5;208`, or with colons `38:2::255:128:0`.
    private mutating func select(_ parameters: String) {
        let groups = parameters.split(separator: ";", omittingEmptySubsequences: false).map { $0.split(separator: ":", omittingEmptySubsequences: false).map { Int($0) } }
        var at = 0
        while at < groups.count {
            let group = groups[at], code = group[0] ?? 0
            at += 1
            switch code {
            case 0: style = .plain
            case 1: style.isBold = true
            case 2: style.isDim = true
            case 3: style.isItalic = true
            case 4: style.isUnderlined = group.count < 2 || group[1] != 0
            case 7: style.isInverse = true
            case 9: style.isStruck = true
            case 21: style.isUnderlined = true
            case 22: style.isBold = false; style.isDim = false
            case 23: style.isItalic = false
            case 24: style.isUnderlined = false
            case 27: style.isInverse = false
            case 29: style.isStruck = false
            case 30 ... 37: style.foreground = .palette(UInt8(code - 30))
            case 39: style.foreground = nil
            case 40 ... 47: style.background = .palette(UInt8(code - 40))
            case 49: style.background = nil
            case 90 ... 97: style.foreground = .palette(UInt8(code - 90 + 8))
            case 100 ... 107: style.background = .palette(UInt8(code - 100 + 8))
            case 38, 48, 58:
                let color: TerminalColor?
                if group.count > 1 {
                    color = Self.color(group[1], Array(group.dropFirst(2)), hasColons: true)
                } else {
                    let kind = at < groups.count ? groups[at][0] : nil
                    let length = kind == 2 ? 3 : kind == 5 ? 1 : 0
                    let values = groups.dropFirst(at + 1).prefix(length).map { $0[0] }
                    color = Self.color(kind, values, hasColons: false)
                    at += 1 + length
                }
                if let color, code == 38 { style.foreground = color }
                if let color, code == 48 { style.background = color }
            default: break
            }
        }
    }

    /// `kind` 5 with a number, or 2 with red, green and blue; in the colon form a colour space may come before them.
    private static func color(_ kind: Int?, _ values: [Int?], hasColons: Bool) -> TerminalColor? {
        switch kind {
        case 5:
            return values.first.flatMap { $0 }.flatMap { UInt8(exactly: $0) }.map { .palette($0) }
        case 2:
            let parts = hasColons && values.count > 3 ? Array(values.dropFirst().prefix(3)) : values
            let bytes = parts.compactMap { UInt8(exactly: $0 ?? 0) }
            return bytes.count == 3 ? .rgb(bytes[0], bytes[1], bytes[2]) : nil
        default: return nil
        }
    }
}
