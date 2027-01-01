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
    /// A terminal under its split tab's row, which already says the tab's name.
    var isInSplitTab = false

    var id: String {
        switch kind {
        case .session(let session): "s:" + session.id
        case .window(let window, _): "w:" + window.id
        case .terminal(let terminal): "t:" + terminal.id
        }
    }

    var terminal: RexTerminal? { if case .terminal(let terminal) = kind { terminal } else { nil } }

    /// The tab the row is, or is in; nil for a session.
    var windowId: String? {
        switch kind {
        case .session: nil
        case .window(let window, _): window.id
        case .terminal(let terminal): terminal.windowId
        }
    }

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
        case .window(let window, _): tabName(window.label) ?? "Tab"
        case .terminal(let terminal): terminalRowName(terminal, isInSplitTab: isInSplitTab)
        }
    }
}

/// The name a person gave the tab, as the app's rows have it: nil for none and for the one Rex gives by itself.
func tabName(_ label: String) -> String? {
    let unnamed = "\0"
    let name = terminalTitle(RexTerminal(id: "", sessionId: "", windowId: "", title: unnamed, tabLabel: label))
    return name == unnamed ? nil : name
}

/// The name, with the task beside it, so that the end of a long row cuts the task and not the name. Under a named split tab the
/// name is on the row above, so what tells the terminals apart stands here.
func terminalRowName(_ terminal: RexTerminal, isInSplitTab: Bool) -> String {
    let task = terminalTask(terminal)
    if isInSplitTab, tabName(terminal.tabLabel) != nil {
        if !task.isEmpty { return task }
        let place = terminalPlace(terminal)
        return place.isEmpty ? programLook(terminal).name : place
    }
    return task.isEmpty ? terminalTitle(terminal) : terminalTitle(terminal) + " · " + task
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
                rows += window.terminals.map { TreeRow(kind: .terminal($0), indent: 2, isInSplitTab: true) }
            }
        }
    }
    return rows
}
