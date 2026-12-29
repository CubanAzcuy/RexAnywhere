import CorePresenter
import CoreUI
import DataRexApi
import SwiftMultiplatform
import SwiftMultiplatformRuntime

/// Android: Material 3. The server's name on top, then a heading and a card of terminals for each session. Nothing moves when one needs
/// you: a floating button with a count leads to it.
@Composable
func SessionsScreen(_ screen: Screen<SessionsState, SessionsEvent>) {
    let state = screen.state, send = screen.eventSink
    let colors = MaterialThemeValues.colorScheme
    let problem = linkText(state.link)
    Scaffold(topBar: { SessionsBar(state.serverName, send) },
             floatingActionButton: { if !state.needingYou.isEmpty { NeedsYouButton(state.needingYou.count, send) } }) { bars in
        LazyColumn(Modifier.empty.fillMaxSize().padding(bars).wrapContentWidth().widthIn(max: 640), spacing: 8, contentPadding: EdgeInsets(left: 16, top: 4, right: 16, bottom: 104)) { list in
            if !problem.isEmpty {
                list.item(key: "link") { ProblemBanner(problem) }
            }
            for session in state.sessions {
                list.item(key: session.id) { SessionGroup(session, send) }
            }
            if state.sessions.isEmpty, problem.isEmpty {
                list.item(key: "empty") {
                    Column(Modifier.empty.fillMaxWidth().padding(horizontal: 16, vertical: 80), verticalArrangement: .spacedBy(16), horizontalAlignment: .center) {
                        Icon(imageVector: serverIcon, contentDescription: nil, modifier: Modifier.empty.size(48), tint: colors.onSurfaceVariant)
                        Text("No sessions yet", size: 18, fontWeight: .semibold)
                        Button(onClick: { send(.newClicked(sessionId: nil)) }, modifier: Modifier.empty.heightIn(min: 48)) { Text("New Session", size: 16) }
                    }
                }
            }
        }
    }
}

@Composable
private func SessionsBar(_ serverName: String, _ send: EventSink<SessionsEvent>) {
    let open = remember { mutableStateOf(false) }
    let background = MaterialThemeValues.colorScheme.background
    // Between two columns the room for the status bar is made already; a scaffold's bar does not hear of that.
    let insets: WindowInsets? = LocalInColumns.current ? .zero : nil
    TopAppBar(title: {
        Row(horizontalArrangement: .spacedBy(12), verticalAlignment: .center) {
            Icon(imageVector: serverIcon, contentDescription: nil, tint: MaterialThemeValues.colorScheme.onSurfaceVariant)
            Text(serverName.isEmpty ? "Rex" : serverName, size: 20, fontWeight: .semibold, overflow: .ellipsis, maxLines: 1)
        }
    }, actions: {
        Box {
            IconButton(onClick: { open.value = true }) { Icon(imageVector: moreIcon, contentDescription: "More") }
            DropdownMenu(expanded: open.value, onDismissRequest: { open.value = false }) {
                DropdownMenuItem(text: { Text("New Session", size: 16) }, onClick: { open.value = false; send(.newClicked(sessionId: nil)) })
                DropdownMenuItem(text: { Text("Servers", size: 16) }, onClick: { open.value = false; send(.serversClicked) })
            }
        }
    }, windowInsets: insets, colors: TopAppBarDefaults.topAppBarColors(containerColor: background, scrolledContainerColor: background))
}

@Composable
private func ProblemBanner(_ problem: String) {
    let colors = MaterialThemeValues.colorScheme
    Surface(Modifier.empty.fillMaxWidth(), shape: .rounded(16), color: colors.errorContainer, contentColor: colors.onErrorContainer) {
        Row(Modifier.empty.padding(16), horizontalArrangement: .spacedBy(12), verticalAlignment: .center) {
            Icon(imageVector: errorIcon, contentDescription: nil)
            Text(problem, modifier: Modifier.empty.weight(1), size: 15)
        }
    }
}

@Composable
private func NeedsYouButton(_ count: Int, _ send: EventSink<SessionsEvent>) {
    let colors = MaterialThemeValues.colorScheme
    BadgedBox(badge: { Badge { Text("\(count)", size: 13, fontWeight: .bold) } }) {
        FloatingActionButton(onClick: { send(.needsYouClicked) }, shape: .circle, containerColor: colors.primary, contentColor: colors.onPrimary) {
            Icon(imageVector: eyeIcon, contentDescription: "Show what needs you")
        }
    }
}

/// The session's heading, with a new tab and a menu that closes the session at its right, and its terminals on a card.
@Composable
private func SessionGroup(_ session: RexSession, _ send: EventSink<SessionsEvent>) {
    let open = remember { mutableStateOf(false) }
    let colors = MaterialThemeValues.colorScheme
    let terminals = session.terminals
    Column(Modifier.empty.fillMaxWidth()) {
        Box {
            Row(Modifier.empty.fillMaxWidth().combinedClickable(onLongClick: { open.value = true }) {}.padding(start: 16), verticalAlignment: .center) {
                SectionHeading(session.label, Modifier.empty.weight(1))
                IconButton(onClick: { send(.newClicked(sessionId: session.id)) }) {
                    Icon(imageVector: addCircleIcon, contentDescription: "New tab in \(session.label)", tint: colors.onSurfaceVariant)
                }
                Box {
                    IconButton(onClick: { open.value = true }) {
                        Icon(imageVector: moreIcon, contentDescription: "More for \(session.label)", tint: colors.onSurfaceVariant)
                    }
                    DropdownMenu(expanded: open.value, onDismissRequest: { open.value = false }) {
                        DropdownMenuItem(text: { Text("Close Session", size: 16, color: MaterialThemeValues.colorScheme.error) },
                                         onClick: { open.value = false; send(.closeSessionClicked(session)) },
                                         leadingIcon: { Icon(imageVector: closeIcon, contentDescription: nil, tint: MaterialThemeValues.colorScheme.error) })
                    }
                }
            }
        }
        if !terminals.isEmpty {
            GroupCard {
                for (index, terminal) in terminals.enumerated() {
                    key(terminal.id) {
                        if index > 0 { HorizontalDivider(Modifier.empty.padding(start: 64), color: MaterialThemeValues.colorScheme.outlineVariant) }
                        TerminalRow(terminal, send)
                    }
                }
            }
        }
    }
}

/// A short title has its place beside it on one line. A long one has two lines to itself, and the place goes below, where the end of the
/// path, which tells projects apart, stays when it is cut. A long press offers to close the terminal.
@Composable
private func TerminalRow(_ terminal: RexTerminal, _ send: EventSink<SessionsEvent>) {
    let open = remember { mutableStateOf(false) }
    Box {
        TerminalRowLine(terminal, send, onLongClick: { open.value = true })
        DropdownMenu(expanded: open.value, onDismissRequest: { open.value = false }) {
            DropdownMenuItem(text: { Text("Close Terminal", size: 16, color: MaterialThemeValues.colorScheme.error) },
                             onClick: { open.value = false; send(.closeTerminalClicked(terminal)) },
                             leadingIcon: { Icon(imageVector: closeIcon, contentDescription: nil, tint: MaterialThemeValues.colorScheme.error) })
        }
    }
}

@Composable
private func TerminalRowLine(_ terminal: RexTerminal, _ send: EventSink<SessionsEvent>, onLongClick: @escaping () -> Void) {
    let colors = MaterialThemeValues.colorScheme
    let detail = terminalDetail(terminal)
    let word = statusWord(terminal)
    let title = terminalTitle(terminal), place = terminalPlace(terminal)
    let beside = title.count + place.count <= 32
    let line = titleLine(title, beside ? place : "", colors.onSurfaceVariant)
    // A status in one word shares the place's line.
    let below = beside ? "" : detail.count <= 12 ? [detail, place].filter { !$0.isEmpty }.joined(separator: " · ") : place
    let last = !beside && detail.count <= 12 ? "" : detail
    let isOpen = LocalOpenTerminalId.current == terminal.id
    Row(Modifier.empty.fillMaxWidth().background(isOpen ? colors.secondaryContainer : .clear).combinedClickable(onLongClick: onLongClick) { send(.terminalClicked(terminal)) }.heightIn(min: 60).padding(start: 12, top: 10, end: 10, bottom: 10),
        verticalAlignment: .center) {
        ProgramBadge(terminal)
        Column(Modifier.empty.weight(1).padding(start: 12), verticalArrangement: .spacedBy(2)) {
            Text(line, size: 16, lineHeight: .sp(21), overflow: .ellipsis, maxLines: 2)
            if !below.isEmpty {
                Text(below, size: 13, color: colors.onSurfaceVariant, lineHeight: .sp(18), overflow: .middleEllipsis, softWrap: false, maxLines: 1)
            }
            if !last.isEmpty {
                Text(last, size: 13, color: colors.onSurfaceVariant, lineHeight: .sp(18), overflow: .ellipsis, maxLines: 2)
            }
        }
        if word == "Blocked" || word == "Error" {
            Text(word, modifier: Modifier.empty.padding(start: 8).background(colors.secondaryContainer, shape: .rounded(percent: 50)).padding(horizontal: 8, vertical: 3),
                 size: 12, fontWeight: .semibold, color: colors.onSecondaryContainer, maxLines: 1)
        }
        Icon(imageVector: chevronIcon, contentDescription: nil, modifier: Modifier.empty.padding(start: 2), tint: colors.onSurfaceVariant)
    }
}

/// The title, then the place in grey: a line that is too long loses the place first.
private func titleLine(_ title: String, _ place: String, _ grey: Color) -> AnnotatedString {
    let builder = AnnotatedString.Builder()
    builder.withStyle(SpanStyle(fontWeight: .medium)) { $0.append(materialPlainSymbols(title)) }
    if !place.isEmpty { builder.withStyle(SpanStyle(color: grey, fontSize: .sp(14))) { $0.append("  " + place) } }
    return builder.toAnnotatedString()
}
