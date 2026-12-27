import CoreUI
import DataRexApi

/// What a notification about a terminal says.
public struct TerminalAlert: Hashable, Sendable {
    public var terminalId: String
    public var title: String
    public var text: String
    public var sessionLabel: String

    public init(terminalId: String, title: String, text: String, sessionLabel: String) {
        self.terminalId = terminalId
        self.title = title
        self.text = text
        self.sessionLabel = sessionLabel
    }
}

public enum AlertChange: Equatable, Sendable {
    /// Shown, or put in place of the one the terminal already has.
    case post(TerminalAlert)
    case withdraw(terminalId: String)
}

/// What is shown about one terminal.
struct PostedAlert: Equatable, Sendable {
    var alert: TerminalAlert
    var status: ProgramStatus
}

/// What the terminals were at the last look and which of them have a notification. A value: `noting` returns the next one.
public struct AlertBook: Equatable, Sendable {
    var states: [String: ProgramStatus.State]
    var posted: [String: PostedAlert] = [:]

    /// The first look. Nothing is said about what already is so.
    public init(baseline snapshot: RexSnapshot) {
        states = Dictionary(snapshot.terminals.compactMap { terminal in terminal.status.map { (terminal.id, $0.state) } }, uniquingKeysWith: { $1 })
    }

    /// The next look, with what has to be posted and taken away. `open` is the terminal that the person is looking at.
    public func noting(_ snapshot: RexSnapshot, open: String?) -> (book: AlertBook, changes: [AlertChange]) {
        var next = AlertBook(baseline: snapshot)
        var changes: [AlertChange] = []
        for session in snapshot.sessions {
            for terminal in session.terminals {
                guard let status = terminal.status, terminal.id != open else { continue }
                let alert = TerminalAlert(terminalId: terminal.id, title: terminalTitle(terminal), text: terminalDetail(terminal), sessionLabel: session.label)
                if becameWorthSaying(from: states[terminal.id], to: status.state) {
                    next.posted[terminal.id] = PostedAlert(alert: alert, status: status)
                    changes.append(.post(alert))
                } else if let before = posted[terminal.id], before.status.state == status.state {
                    // Still the same matter. Only another question or another message is news; a new title is not.
                    if before.status.waiting == status.waiting && before.status.message == status.message {
                        next.posted[terminal.id] = before
                    } else {
                        next.posted[terminal.id] = PostedAlert(alert: alert, status: status)
                        changes.append(.post(alert))
                    }
                }
            }
        }
        // Gone, moved on, or opened: what was said no longer holds.
        changes += posted.keys.filter { next.posted[$0] == nil }.sorted().map { .withdraw(terminalId: $0) }
        return (next, changes)
    }

    private func becameWorthSaying(from before: ProgramStatus.State?, to state: ProgramStatus.State) -> Bool {
        switch state {
        case .blocked: before != .blocked
        case .done, .error: before == .working
        case .working, .idle: false
        }
    }
}
