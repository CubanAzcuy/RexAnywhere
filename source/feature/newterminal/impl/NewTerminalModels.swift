import CorePresenter
import DataRexApi

public struct NewTerminalState: UiState, Codable {
    /// Nil for a new session.
    public var sessionId: String?
    /// The name of the new session; empty lets the server choose.
    public var label = ""
    public var command = ""
    public var directory = ""
    public var isStarting = false
    public var problem = ""
    /// One tap fills the command.
    public var suggestions = ["claude", "codex", "opencode", "pi"]

    public init(sessionId: String? = nil, label: String = "", command: String = "", directory: String = "", isStarting: Bool = false, problem: String = "") {
        self.sessionId = sessionId
        self.label = label
        self.command = command
        self.directory = directory
        self.isStarting = isStarting
        self.problem = problem
    }
}

public enum NewTerminalEvent: UiEvent {
    case labelChanged(String)
    case commandChanged(String)
    case directoryChanged(String)
    case startClicked
    case backClicked
}
