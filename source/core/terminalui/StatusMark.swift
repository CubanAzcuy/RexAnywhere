import CoreUI
import DataRexApi
import SwiftMultiplatformTerminal

/// A terminal's state as one character and a colour, for a row of the tree.
public struct StatusMark: Equatable, Sendable {
    public var glyph: String
    public var color: Color?
    public var word: String

    public init(_ terminal: RexTerminal) {
        word = statusWord(terminal)
        switch terminal.status?.state {
        case .blocked: (glyph, color) = ("!", .yellow)
        case .working: (glyph, color) = ("●", .cyan)
        case .done: (glyph, color) = ("✓", .green)
        case .error: (glyph, color) = ("✗", .red)
        case .idle, nil: (glyph, color) = (terminal.needsYou ? "!" : "·", terminal.needsYou ? .yellow : nil)
        }
    }
}

/// One line about the link to the server; empty when it stands.
public func linkWords(_ link: RexLink) -> String {
    switch link {
    case .none: "Not connected."
    case .connecting: "Connecting…"
    case .connected: ""
    case .failed(_, let reason): reason
    }
}
