import CorePresenter
import DataRexApi

public struct SessionsState: UiState {
    public var link = RexLink.none
    public var sessions: [RexSession] = []
    /// The terminals that wait for a person, first to last as the server lists them.
    public var needingYou: [RexTerminal] = []

    public init(link: RexLink = .none, sessions: [RexSession] = [], needingYou: [RexTerminal] = []) {
        self.link = link
        self.sessions = sessions
        self.needingYou = needingYou
    }
}

public enum SessionsEvent: UiEvent {
    case terminalClicked(RexTerminal)
    /// The first of those that need you.
    case needsYouClicked
    /// A new tab in that session; nil for a new session.
    case newClicked(sessionId: String?)
    case closeSessionClicked(RexSession)
    case serversClicked
}
