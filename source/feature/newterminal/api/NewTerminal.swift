import SwiftMultiplatformNavigation

/// Starts a program in a new tab of a session, or in a new session.
public struct NewTerminal: NavKey {
    /// Nil for a new session.
    public let sessionId: String?
    public init(sessionId: String? = nil) { self.sessionId = sessionId }
}
