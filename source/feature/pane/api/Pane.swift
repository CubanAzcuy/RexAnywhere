import SwiftMultiplatformNavigation

/// One terminal: what it shows, and a way to answer it.
public struct Pane: NavKey {
    /// The block's id.
    public let terminalId: String
    public init(terminalId: String) { self.terminalId = terminalId }
}
