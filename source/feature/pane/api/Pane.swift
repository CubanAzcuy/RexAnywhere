import SwiftMultiplatformNavigation

/// One terminal: what it shows, and a way to answer it.
public struct Pane: NavKey {
    /// The block's id.
    public let terminalId: String
    public init(terminalId: String) { self.terminalId = terminalId }
}

/// The text of a terminal, to select from and copy.
public struct PaneText: NavKey {
    public let terminalId: String
    public init(terminalId: String) { self.terminalId = terminalId }
}
