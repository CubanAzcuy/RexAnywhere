import CorePresenter
import CoreTerminalUI
import CoreUI
import DataRexApi
import Foundation
import SwiftMultiplatformRuntime
import SwiftMultiplatformTerminal

/// How long the selection rests on a terminal before its text is opened beside the tree.
private let restMillis = 150

/// What the tree remembers between drawings: the row that is selected, by what it is and not by where it stands, and the terminal
/// it last moved to because that one was opened.
private final class TreeKept {
    var selectedId: String?
    var followedTerminalId: String?
    /// The terminal whose text the tree last opened by resting on it.
    var openedTerminalId: String?
}

/// What is asked before something is closed: the presenter's question (`SessionsState.closingTerminal`, `closing`).
private enum Closing: Equatable {
    case terminal(RexTerminal)
    case session(RexSession)
}

/// The tab being renamed and what its field holds. `given` is what the field started with.
private struct Renaming: Equatable {
    var window: RexWindow
    var sessionId: String
    var given: String
    var text: String
}

@Composable
func SessionsPanel(
    _ state: SessionsState,
    _ send: EventSink<SessionsEvent>,
    shownTerminalId: String?,
    hasDetail: Bool
) {
    let focus = LocalPanelFocus.current, ownTerminalId = LocalOwnTerminalId.current,
        readOnly = LocalReadOnly.current
    let isActive = focus.side == .list
    let rows = treeRows(state.sessions)
    let list = rememberListState()
    let kept = remember { TreeKept() }
    let closing: Closing? =
        state.closingTerminal.map(Closing.terminal) ?? state.closing.map(Closing.session)
    let renaming = remember { mutableStateOf(nil as Renaming?) }
    let isAsking = closing != nil || renaming.value != nil
    let row = rememberSelectedRow(rows, list, kept, shownTerminalId: shownTerminalId)
    OpenResting(row?.terminal, hasDetail: hasDetail, kept, send)
    let tree = Tree(
        state: state,
        send: send,
        rows: rows,
        row: row,
        list: list,
        kept: kept,
        renaming: renaming,
        focus: focus,
        hasDetail: hasDetail,
        ownTerminalId: ownTerminalId,
        readOnly: readOnly
    )

    Panel(
        state.serverName.isEmpty ? "Sessions" : state.serverName,
        modifier: Modifier.fillMaxSize(),
        color: isActive ? .cyan : nil
    ) {
        Column(Modifier.fillMaxSize()) {
            TreeHeading(state.link, needingYou: state.needingYou.count, isEmpty: rows.isEmpty)
            TreeList(tree, isActive: isActive, isAsking: isAsking)
            if isActive { TreeHint(readOnly: readOnly) }
        }
        if let tab = renaming.value { RenameAsked(tab, renaming, send) }
        CloseQuestion(closing, rows, send)
    }
}

/// What the tree's list and its keys work with.
private struct Tree {
    var state: SessionsState
    var send: EventSink<SessionsEvent>
    var rows: [TreeRow]
    var row: TreeRow?
    var list: ListState
    var kept: TreeKept
    var renaming: MutableState<Renaming?>
    var focus: PanelFocus
    var hasDetail: Bool
    var ownTerminalId: String?
    var readOnly: Bool
}

/// The selected row stays the same row while others come and go; the first terminal is selected at the start; and a terminal
/// that was opened from elsewhere (a new one, the one that needs you) is selected when it is in the tree.
@Composable
private func rememberSelectedRow(
    _ rows: [TreeRow],
    _ list: ListState,
    _ kept: TreeKept,
    shownTerminalId: String?
) -> TreeRow? {
    var selected = min(list.selected, max(0, rows.count - 1))
    if let shownTerminalId, shownTerminalId != kept.followedTerminalId,
        let at = rows.firstIndex(where: { $0.id == "t:" + shownTerminalId })
    {
        kept.followedTerminalId = shownTerminalId
        selected = at
    } else if let id = kept.selectedId, rows.indices.contains(selected), rows[selected].id != id,
        let at = rows.firstIndex(where: { $0.id == id })
    {
        selected = at
    } else if kept.selectedId == nil, let at = rows.firstIndex(where: { $0.terminal != nil }) {
        selected = at
    }
    let row = rows.indices.contains(selected) ? rows[selected] : nil
    kept.selectedId = row?.id
    let settled = selected
    SideEffect { if list.selected != settled { list.selected = settled } }
    return row
}

/// The text of the terminal the selection rests on is opened beside the tree, and again when what was there is closed. What
/// something else opened meanwhile (the form for a new terminal, the new terminal itself) is left there.
@Composable
private func OpenResting(
    _ resting: RexTerminal?,
    hasDetail: Bool,
    _ kept: TreeKept,
    _ send: EventSink<SessionsEvent>
) {
    LaunchedEffect(resting?.id, hasDetail) { _ in
        guard let resting, !(hasDetail && kept.openedTerminalId == resting.id) else { return }
        try? await delay(restMillis)
        guard !Task.isCancelled else { return }
        kept.openedTerminalId = resting.id
        send(.terminalClicked(resting))
    }
}

private func handleTreeKey(_ event: KeyEvent, _ tree: Tree) -> Bool {
    let list = tree.list, rows = tree.rows, row = tree.row, send = tree.send, focus = tree.focus
    if list.handle(event.key, count: rows.count) {
        tree.kept.selectedId = rows.indices.contains(list.selected) ? rows[list.selected].id : nil
        return true
    }
    switch event.key {
    case .enter, .right, .tab:
        if let terminal = row?.terminal { send(.terminalClicked(terminal)) }
        if row?.terminal != nil || (tree.hasDetail && event.key == .tab) { focus.toDetail() }
    case .character("a"):
        guard !tree.state.needingYou.isEmpty else { return true }
        send(.needsYouClicked)
        focus.toDetail()
    case .character("s"): send(.serversClicked)
    case .character("n") where !tree.readOnly:
        send(.newClicked(sessionId: row?.sessionId))
        focus.toDetail()
    case .character("N") where !tree.readOnly:
        send(.newClicked(sessionId: nil))
        focus.toDetail()
    case .character("r") where !tree.readOnly: startRenaming(tree)
    case .character("x") where !tree.readOnly: askToClose(tree)
    default: return false
    }
    return true
}

/// Of the tab the row is, or the tab its terminal is in; a session's row has none.
private func startRenaming(_ tree: Tree) {
    guard let windowId = tree.row?.windowId,
        let session = tree.state.sessions.first(where: { $0.id == tree.row?.sessionId }),
        let window = session.windows.first(where: { $0.id == windowId })
    else { return }
    let given = tabName(window.label) ?? ""
    tree.renaming.value = Renaming(window: window, sessionId: session.id, given: given, text: given)
}

private func askToClose(_ tree: Tree) {
    switch tree.row?.kind {
    case .terminal(let terminal):
        if terminal.id != tree.ownTerminalId { tree.send(.closeTerminalClicked(terminal)) }
    case .session(let session): tree.send(.closeSessionClicked(session))
    case .window, nil: break
    }
}

/// The state of the link, and how many terminals need the person.
@Composable
private func TreeHeading(_ link: RexLink, needingYou: Int, isEmpty: Bool) {
    let words = linkWords(link)
    if !words.isEmpty { Text(words, color: .yellow, maxLines: 2) }
    if needingYou != 0 {
        Text(
            needingYou == 1 ? "1 needs you" : "\(needingYou) need you",
            color: .yellow,
            style: .bold,
            maxLines: 1
        )
    }
    if isEmpty, words.isEmpty { Text("No sessions.", style: .dim) }
}

@Composable
private func TreeList(_ tree: Tree, isActive: Bool, isAsking: Bool) {
    let keys: (KeyEvent) -> Bool = { handleTreeKey($0, tree) }
    // A new node takes the keys when the panel gets them back, also after a question was answered.
    key(isActive && !isAsking) {
        let listens = isActive && !isAsking
        SelectableList(
            tree.rows,
            id: \.id,
            state: tree.list,
            modifier: listens
                ? Modifier
                    .weight(1)
                    .fillMaxWidth()
                    .focusable(highlight: false)
                    .focusedWhenShown()
                    .onKeyEvent(keys)
                : Modifier
                    .weight(1)
                    .fillMaxWidth()
        ) { row, isSelected in
            TreeRowLine(
                row,
                isSelected: isSelected,
                isOwn: row.terminal?.id == tree.ownTerminalId
            )
        }
    }
}

@Composable
private func TreeHint(readOnly: Bool) {
    Text(
        readOnly
            ? "enter open  a needs you  s servers  (read only)"
            : "enter open  n tab  N session  r rename  x close  a needs you  s servers",
        style: .dim,
        maxLines: 2
    )
}

@Composable
private func RenameAsked(
    _ tab: Renaming,
    _ renaming: MutableState<Renaming?>,
    _ send: EventSink<SessionsEvent>
) {
    RenameDialog(tab.text, onValueChange: { renaming.value?.text = $0 }) { isConfirmed in
        // What was typed last: several keys can come before the screen is drawn again.
        guard let tab = renaming.value else { return }
        renaming.value = nil
        let name = tab.text.trimmingCharacters(in: .whitespaces)
        if isConfirmed, name != tab.given {
            send(.tabRenamed(tab.window, sessionId: tab.sessionId, label: name))
        }
    }
}

@Composable
private func CloseQuestion(
    _ closing: Closing?,
    _ rows: [TreeRow],
    _ send: EventSink<SessionsEvent>
) {
    switch closing {
    case .terminal(let terminal):
        ConfirmDialog(
            "Close terminal",
            "Close \(rows.first { $0.terminal?.id == terminal.id }?.title ?? terminalTitle(terminal))? The program in it ends.",
            yes: "close"
        ) { yes in
            send(yes ? .closeTerminalConfirmed : .closeTerminalDismissed)
        }
    case .session(let session):
        ConfirmDialog(
            "Close session",
            "Close \(session.label.isEmpty ? "this session" : session.label) and its \(session.terminals.count) terminals?",
            yes: "close"
        ) { yes in
            send(yes ? .closeSessionConfirmed : .closeSessionDismissed)
        }
    case nil: Box()
    }
}

/// A box with the tab's name in a field: Enter renames, Escape leaves it as it was.
@Composable
private func RenameDialog(
    _ name: String,
    onValueChange: @escaping (String) -> Void,
    onAnswer: @escaping (Bool) -> Void
) {
    /// The box keeps Escape, and the keys that would take the focus out of its field.
    let keys: (KeyEvent) -> Bool = { event in
        switch event.key {
        case .escape: onAnswer(false)
        case .tab, .backTab, .up, .down: break
        default: return false
        }
        return true
    }
    Dialog("Rename tab") {
        Column(spacing: 1) {
            TextField(
                name,
                onValueChange: onValueChange,
                modifier: Modifier
                    .fillMaxWidth()
                    .focusedWhenShown(),
                placeholder: "no name",
                onPreviewKey: keys,
                onSubmit: { onAnswer(true) }
            )
            Text("enter rename  esc cancel", style: .dim, maxLines: 1)
        }
    }
}

@Composable
private func TreeRowLine(_ row: TreeRow, isSelected: Bool, isOwn: Bool) {
    let indent = String(repeating: "  ", count: row.indent)
    switch row.kind {
    case .session, .window:
        Text(
            indent + (row.indent == 0 ? "▾ " : "▸ ") + row.title,
            style: row.indent == 0 ? .bold : [],
            maxLines: 1
        )
    case .terminal(let terminal):
        let mark = StatusMark(terminal)
        Row(spacing: 1) {
            Text(indent + mark.glyph, color: mark.color, maxLines: 1)
            Text(
                row.title,
                modifier: Modifier.weight(1),
                style: isSelected ? .bold : [],
                maxLines: 1
            )
            if isOwn {
                Text("you are here", style: .dim, maxLines: 1)
            } else if !mark.word.isEmpty {
                Text(mark.word.lowercased(), color: mark.color, maxLines: 1)
            }
        }
    }
}
