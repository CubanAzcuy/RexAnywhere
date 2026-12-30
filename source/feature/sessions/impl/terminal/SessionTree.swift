import CoreUI
import DataRexApi

/// One row of the tree of sessions, tabs and terminals.
struct TreeRow: Identifiable, Equatable {
    enum Kind: Equatable {
        case session(RexSession)
        /// A tab with more than one terminal in it.
        case window(RexWindow, session: RexSession)
        case terminal(RexTerminal)
    }

    var kind: Kind
    var indent: Int

    var id: String {
        switch kind {
        case .session(let session): "s:" + session.id
        case .window(let window, _): "w:" + window.id
        case .terminal(let terminal): "t:" + terminal.id
        }
    }

    var terminal: RexTerminal? { if case .terminal(let terminal) = kind { terminal } else { nil } }

    /// The session the row is in, for a new tab beside it.
    var sessionId: String {
        switch kind {
        case .session(let session): session.id
        case .window(_, let session): session.id
        case .terminal(let terminal): terminal.sessionId
        }
    }

    var title: String {
        switch kind {
        case .session(let session): session.label.isEmpty ? "Session" : session.label
        case .window(let window, _): window.label.isEmpty ? "Tab" : window.label
        case .terminal(let terminal): terminalTitle(terminal)
        }
    }
}

/// Sessions, each with its tabs. A tab with one terminal is that terminal's row; a split tab is a row with its terminals under it.
func treeRows(_ sessions: [RexSession]) -> [TreeRow] {
    var rows: [TreeRow] = []
    for session in sessions {
        rows.append(TreeRow(kind: .session(session), indent: 0))
        for window in session.windows {
            if window.terminals.count == 1 {
                rows.append(TreeRow(kind: .terminal(window.terminals[0]), indent: 1))
            } else {
                rows.append(TreeRow(kind: .window(window, session: session), indent: 1))
                rows += window.terminals.map { TreeRow(kind: .terminal($0), indent: 2) }
            }
        }
    }
    return rows
}
