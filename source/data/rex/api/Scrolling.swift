/// What the program in a terminal has asked of it, as far as scrolling goes. A full-screen program (an agent, `less`, `vim`) draws on the
/// alternate screen and keeps its own history: the server has only what it shows, and it scrolls when it is told the mouse wheel turned.
public struct TerminalModes: Hashable, Sendable {
    public var isAlternateScreen: Bool
    /// Any of the modes 1000, 1002 and 1003.
    public var reportsMouse: Bool
    /// Mode 1006.
    public var usesSgrMouse: Bool
    /// Mode 1007: without mouse reports, the wheel is arrow keys on the alternate screen.
    public var alternateScroll: Bool
    /// Mode 1: the arrows are then `ESC O A`, not `ESC [ A`.
    public var usesApplicationCursorKeys: Bool

    public init(isAlternateScreen: Bool = false, reportsMouse: Bool = false, usesSgrMouse: Bool = false, alternateScroll: Bool = false,
                usesApplicationCursorKeys: Bool = false) {
        self.isAlternateScreen = isAlternateScreen
        self.reportsMouse = reportsMouse
        self.usesSgrMouse = usesSgrMouse
        self.alternateScroll = alternateScroll
        self.usesApplicationCursorKeys = usesApplicationCursorKeys
    }

    /// The answer of `com.superlogical.terminal.modes`.
    public init(_ answer: JSONValue) {
        // ANSI modes have numbers of their own, which are not these.
        let set = Set(answer["modes"].array.filter { $0["set"].bool == true && $0["ansi"].bool != true }.compactMap { $0["number"].int })
        self.init(isAlternateScreen: answer["screen"].string == "alternate", reportsMouse: !set.isDisjoint(with: [1000, 1002, 1003]),
                  usesSgrMouse: set.contains(1006), alternateScroll: set.contains(1007), usesApplicationCursorKeys: set.contains(1))
    }

    /// Whether scrolling goes to the program. Otherwise the history is the server's, and the app scrolls its own text.
    public var scrollsItsHistory: Bool { isAlternateScreen && (reportsMouse || alternateScroll) }

    /// What to type into the terminal for that many notches of the wheel, negative towards older text. Empty when there is nothing to tell
    /// the program.
    public func scrollInput(_ lines: Int) -> String {
        guard scrollsItsHistory, lines != 0 else { return "" }
        let isUp = lines < 0
        let notch: String
        if reportsMouse {
            // The cell the wheel turns over: column 10 of row 10, inside any terminal.
            if usesSgrMouse { notch = "\u{1B}[<\(isUp ? 64 : 65);10;10M" }
            else { notch = "\u{1B}[M" + String(UnicodeScalar(UInt8(32 + (isUp ? 64 : 65)))) + "**" }          // `*` is 32 + 10
        } else {
            notch = (usesApplicationCursorKeys ? "\u{1B}O" : "\u{1B}[") + (isUp ? "A" : "B")
        }
        return String(repeating: notch, count: min(abs(lines), Self.mostNotches))
    }

    /// In one write.
    public static let mostNotches = 2000
}
