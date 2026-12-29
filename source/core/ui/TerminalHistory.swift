import DataRexApi

/// What a terminal's view shows and is told: the rows that were seen, and what is known about what stands above them.
public struct TerminalHistory: Hashable, Sendable {
    public var rows: TerminalScreen
    /// Rows of a full-screen program that do not scroll, shown above the list.
    public var header: TerminalScreen
    /// The number of the first row, which stays with a row while others are put above it, and how often the list was started again.
    public var base, generation: Int
    /// The program keeps the history itself.
    public var isProgram: Bool
    /// There may be more above, and more is on its way.
    public var hasEarlier, isLoadingEarlier: Bool
    /// What the list was last asked to do.
    public var command: TerminalCommand?

    public init(rows: TerminalScreen, header: TerminalScreen = .empty, base: Int = 0, generation: Int = 0, isProgram: Bool = false, hasEarlier: Bool = false,
                isLoadingEarlier: Bool = false, command: TerminalCommand? = nil) {
        self.rows = rows
        self.header = header
        self.base = base
        self.generation = generation
        self.isProgram = isProgram
        self.hasEarlier = hasEarlier
        self.isLoadingEarlier = isLoadingEarlier
        self.command = command
    }
}
