import CorePresenter
import DataRexApi

public struct SessionsState: UiState {
    public var link = RexLink.none
    public var sessions: [RexSession] = []
    /// The terminals that wait for a person, first to last as the server lists them.
    public var needingYou: [RexTerminal] = []
    /// What the person calls the server, else its address; empty without one.
    public var serverName = ""

    public init(link: RexLink = .none, sessions: [RexSession] = [], needingYou: [RexTerminal] = [], serverName: String = "") {
        self.link = link
        self.sessions = sessions
        self.needingYou = needingYou
        self.serverName = serverName
    }
}

public enum SessionsEvent: UiEvent {
    case terminalClicked(RexTerminal)
    /// The first of those that need you.
    case needsYouClicked
    /// A new tab in that session; nil for a new session.
    case newClicked(sessionId: String?)
    case closeSessionClicked(RexSession)
    /// Closes the terminal and ends the program in it.
    case closeTerminalClicked(RexTerminal)
    case serversClicked
}
