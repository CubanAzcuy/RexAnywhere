import CorePresenter
import DataRexApi

public struct SessionsState: UiState {
    public var link = RexLink.none
    public var sessions: [RexSession] = []
    /// The terminals that wait for a person, first to last as the server lists them.
    public var needingYou: [RexTerminal] = []
    /// What the person calls the server, else its address; empty without one.
    public var serverName = ""
    /// The session a person asked to close, while the question whether to is up.
    public var closing: RexSession?
    /// The terminal a person asked to close, while the question whether to is up.
    public var closingTerminal: RexTerminal?

    public init(link: RexLink = .none, sessions: [RexSession] = [], needingYou: [RexTerminal] = [], serverName: String = "", closing: RexSession? = nil, closingTerminal: RexTerminal? = nil) {
        self.link = link
        self.sessions = sessions
        self.needingYou = needingYou
        self.serverName = serverName
        self.closing = closing
        self.closingTerminal = closingTerminal
    }
}

public enum SessionsEvent: UiEvent {
    case terminalClicked(RexTerminal)
    /// The first of those that need you.
    case needsYouClicked
    /// A new tab in that session; nil for a new session.
    case newClicked(sessionId: String?)
    /// Asks first: `closing` is set until one of the next two.
    case closeSessionClicked(RexSession)
    case closeSessionConfirmed
    case closeSessionDismissed
    /// Asks first: `closingTerminal` is set until one of the next two. Confirmed, the terminal is closed and the program in it ends.
    case closeTerminalClicked(RexTerminal)
    case closeTerminalConfirmed
    case closeTerminalDismissed
    /// A new name for a tab; an empty one takes its name away.
    case tabRenamed(RexWindow, sessionId: String, label: String)
    case serversClicked
}
