import CorePresenter
import CoreUI
import DataRexApi
import SwiftMultiplatform
import SwiftMultiplatformMaterial3
import SwiftMultiplatformRuntime

/// Android and Linux: Material 3. The server's name on top, with what is wrong with the link under it, then a heading and a card of terminals for each session. Nothing moves when one needs
/// you: a floating button with a count leads to it.
@Composable
func SessionsScreen(_ screen: Screen<SessionsState, SessionsEvent>) {
    let state = screen.state, send = screen.eventSink
    let colors = MaterialThemeValues.colorScheme
    let problem = linkText(state.link)
    // With rows on the screen, a line above them would move them under a finger: then the bar says it.
    let isListed = !state.sessions.isEmpty
    Scaffold(
        topBar: { SessionsBar(state.serverName, isListed ? state.link : nil, send) },
        floatingActionButton: {
            if !state.needingYou.isEmpty { NeedsYouButton(state.needingYou.count, send) }
        }
    ) { bars in
        LazyColumn(
            Modifier.empty
                .fillMaxSize()
                .padding(bars)
                .wrapContentWidth()
                .widthIn(max: 640),
            contentPadding: EdgeInsets(left: 16, top: 4, right: 16, bottom: 104)
        ) { list in
            if !problem.isEmpty, !isListed {
                list.item(key: "link") { ProblemBanner(problem) }
            }
            // Each terminal is an item of its own: as one item, a session composed all its terminals to show one, which held up the way back.
            for (index, session) in state.sessions.enumerated() {
                let terminals = session.terminals
                list.item(key: session.id, contentType: "heading") {
                    SessionHeader(session, isFirst: index == 0, send)
                }
                list.items(terminals, key: { $0.id }, contentType: { _ in "terminal" }) {
                    terminal in
                    CardRow(
                        terminal,
                        isFirst: terminal.id == terminals.first?.id,
                        isLast: terminal.id == terminals.last?.id,
                        send
                    )
                }
            }
            if state.sessions.isEmpty, problem.isEmpty {
                list.item(key: "empty") { NoSessions(send) }
            }
        }
    }
    if let closing = state.closing { CloseSessionDialog(closing, send) }
    if let terminal = state.closingTerminal {
        CloseTerminalDialog(
            terminal,
            onClose: { send(.closeTerminalConfirmed) },
            onCancel: { send(.closeTerminalDismissed) }
        )
    }
}

@Composable
private func NoSessions(_ send: EventSink<SessionsEvent>) {
    Column(
        Modifier.empty
            .fillMaxWidth()
            .padding(horizontal: 16, vertical: 80),
        verticalArrangement: .spacedBy(16),
        horizontalAlignment: .center
    ) {
        Icon(
            imageVector: serverIcon,
            contentDescription: nil,
            modifier: Modifier.empty.size(48),
            tint: MaterialThemeValues.colorScheme.onSurfaceVariant
        )
        Text("No sessions yet", size: 18, fontWeight: .semibold)
        Button(
            onClick: { send(.newClicked(sessionId: nil)) },
            modifier: Modifier.empty.heightIn(min: 48)
        ) { Text("New Session", size: 16) }
    }
}

@Composable
private func CloseSessionDialog(_ session: RexSession, _ send: EventSink<SessionsEvent>) {
    let count = session.terminals.count
    let ends = count == 0
        ? "It ends for everyone who has it open."
        : count == 1
            ? "Its terminal and the program in it end."
            : "Its \(count) terminals and the programs in them end."
    AlertDialog(
        onDismissRequest: { send(.closeSessionDismissed) },
        confirmButton: {
            TextButton(onClick: { send(.closeSessionConfirmed) }) {
                Text("Close", color: MaterialThemeValues.colorScheme.error)
            }
        },
        dismissButton: { TextButton(onClick: { send(.closeSessionDismissed) }) { Text("Cancel") } },
        title: { Text("Close session \(session.label)?") },
        text: { Text(ends) }
    )
}

/// `link` is nil while the list has nothing to keep still and says itself what is wrong.
@Composable
private func SessionsBar(_ serverName: String, _ link: RexLink?, _ send: EventSink<SessionsEvent>) {
    let open = remember { mutableStateOf(false) }
    let background = MaterialThemeValues.colorScheme.background
    TopAppBar(
        title: {
            Row(horizontalArrangement: .spacedBy(12), verticalAlignment: .center) {
                Icon(
                    imageVector: serverIcon,
                    contentDescription: nil,
                    tint: MaterialThemeValues.colorScheme.onSurfaceVariant
                )
                Column {
                    Text(
                        serverName.isEmpty ? "Rex" : serverName,
                        size: 20,
                        fontWeight: .semibold,
                        lineHeight: .sp(25),
                        overflow: .ellipsis,
                        maxLines: 1
                    )
                    if let link, link != .none, !linkText(link).isEmpty { LinkLine(link) }
                }
            }
        },
        actions: {
            Box {
                IconButton(onClick: { open.value = true }) {
                    Icon(imageVector: moreIcon, contentDescription: "More")
                }
                DropdownMenu(expanded: open.value, onDismissRequest: { open.value = false }) {
                    DropdownMenuItem(
                        text: { Text("New Session", size: 16) },
                        onClick: {
                            open.value = false; send(.newClicked(sessionId: nil))
                        }
                    )
                    DropdownMenuItem(
                        text: { Text("Servers", size: 16) },
                        onClick: {
                            open.value = false; send(.serversClicked)
                        }
                    )
                }
            }
        },
        colors: TopAppBarDefaults.topAppBarColors(
            containerColor: background,
            scrolledContainerColor: background
        )
    )
}

/// Why there is no link, in one line. The servers page has the whole of a failure.
@Composable
private func LinkLine(_ link: RexLink) {
    let colors = MaterialThemeValues.colorScheme
    switch link {
    case .failed(_, let reason):
        Text(
            reason,
            size: 13,
            color: colors.error,
            lineHeight: .sp(17),
            overflow: .ellipsis,
            maxLines: 1
        )
    default:
        Text(
            "Connecting…",
            size: 13,
            color: colors.onSurfaceVariant,
            lineHeight: .sp(17),
            maxLines: 1
        )
    }
}

@Composable
private func ProblemBanner(_ problem: String) {
    let colors = MaterialThemeValues.colorScheme
    Surface(
        Modifier.empty.fillMaxWidth(),
        shape: .rounded(16),
        color: colors.errorContainer,
        contentColor: colors.onErrorContainer
    ) {
        Row(
            Modifier.empty.padding(16),
            horizontalArrangement: .spacedBy(12),
            verticalAlignment: .center
        ) {
            Icon(imageVector: errorIcon, contentDescription: nil)
            Text(problem, modifier: Modifier.empty.weight(1), size: 15)
        }
    }
}

@Composable
private func NeedsYouButton(_ count: Int, _ send: EventSink<SessionsEvent>) {
    let colors = MaterialThemeValues.colorScheme
    BadgedBox(badge: { Badge { Text("\(count)", size: 13, fontWeight: .bold) } }) {
        FloatingActionButton(
            onClick: { send(.needsYouClicked) },
            shape: .circle,
            containerColor: colors.primary,
            contentColor: colors.onPrimary
        ) {
            Icon(imageVector: eyeIcon, contentDescription: "Show what needs you")
        }
    }
}

/// The session's heading, with a new tab and a menu that closes the session at its right.
@Composable
private func SessionHeader(_ session: RexSession, isFirst: Bool, _ send: EventSink<SessionsEvent>) {
    let open = remember { mutableStateOf(false) }
    let colors = MaterialThemeValues.colorScheme
    Box(Modifier.empty.padding(top: isFirst ? 0 : 8)) {
        Row(
            Modifier.empty
                .fillMaxWidth()
                .combinedClickable(onLongClick: { open.value = true }) {}
                .padding(start: 16),
            verticalAlignment: .center
        ) {
            SectionHeading(session.label, Modifier.empty.weight(1))
            IconButton(onClick: { send(.newClicked(sessionId: session.id)) }) {
                Icon(
                    imageVector: addCircleIcon,
                    contentDescription: "New tab in \(session.label)",
                    tint: colors.onSurfaceVariant
                )
            }
            Box {
                IconButton(onClick: { open.value = true }) {
                    Icon(
                        imageVector: moreIcon,
                        contentDescription: "More for \(session.label)",
                        tint: colors.onSurfaceVariant
                    )
                }
                DropdownMenu(expanded: open.value, onDismissRequest: { open.value = false }) {
                    DropdownMenuItem(
                        text: {
                            Text(
                                "Close Session",
                                size: 16,
                                color: MaterialThemeValues.colorScheme.error
                            )
                        },
                        onClick: {
                            open.value = false; send(.closeSessionClicked(session))
                        },
                        leadingIcon: {
                            Icon(
                                imageVector: closeIcon,
                                contentDescription: nil,
                                tint: MaterialThemeValues.colorScheme.error
                            )
                        }
                    )
                }
            }
        }
    }
}

/// A terminal's part of its session's card, which is rounded at the first and the last.
@Composable
private func CardRow(
    _ terminal: RexTerminal,
    isFirst: Bool,
    isLast: Bool,
    _ send: EventSink<SessionsEvent>
) {
    let top: CGFloat = isFirst ? 20 : 0, bottom: CGFloat = isLast ? 20 : 0
    Surface(
        Modifier.empty.fillMaxWidth(),
        shape: .rounded(topStart: top, topEnd: top, bottomEnd: bottom, bottomStart: bottom),
        color: MaterialThemeValues.colorScheme.surfaceContainer
    ) {
        Column(Modifier.empty.fillMaxWidth()) {
            if !isFirst {
                HorizontalDivider(
                    Modifier.empty.padding(start: 64),
                    color: MaterialThemeValues.colorScheme.outlineVariant
                )
            }
            TerminalRow(terminal, send)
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
            DropdownMenuItem(
                text: {
                    Text("Close Terminal", size: 16, color: MaterialThemeValues.colorScheme.error)
                },
                onClick: {
                    open.value = false; send(.closeTerminalClicked(terminal))
                },
                leadingIcon: {
                    Icon(
                        imageVector: closeIcon,
                        contentDescription: nil,
                        tint: MaterialThemeValues.colorScheme.error
                    )
                }
            )
        }
    }
}

@Composable
private func TerminalRowLine(
    _ terminal: RexTerminal,
    _ send: EventSink<SessionsEvent>,
    onLongClick: @escaping () -> Void
) {
    let colors = MaterialThemeValues.colorScheme
    let detail = terminalDetail(terminal)
    let word = statusWord(terminal)
    let title = terminalTitle(terminal), place = terminalPlace(terminal),
        task = terminalTask(terminal)
    let beside = task.isEmpty && title.count + place.count <= 32
    let line = titleLine(title, beside ? place : "", colors.onSurfaceVariant)
    // A status in one word shares the place's line.
    // A task has a line of its own, with the place after it, where the end is cut first.
    let shares = !beside && task.isEmpty && detail.count <= 12
    let below = !task.isEmpty
        ? [materialPlainSymbols(task), place]
            .filter { !$0.isEmpty }
            .joined(separator: " · ")
        : beside
            ? ""
            : shares
                ? [detail, place]
                    .filter { !$0.isEmpty }
                    .joined(separator: " · ") : place
    let last = shares ? "" : detail
    let isOpen = LocalOpenTerminalId.current == terminal.id
    Row(
        Modifier.empty
            .fillMaxWidth()
            .background(isOpen ? colors.secondaryContainer : .clear)
            .combinedClickable(onLongClick: onLongClick) { send(.terminalClicked(terminal)) }
            .heightIn(min: 60)
            .padding(start: 12, top: 10, end: 10, bottom: 10),
        verticalAlignment: .center
    ) {
        ProgramBadge(terminal)
        RowText(
            line,
            below: below,
            last: last,
            cutsMiddle: task.isEmpty,
            Modifier.empty
                .weight(1)
                .padding(start: 12)
        )
        if word == "Blocked" || word == "Error" { StatusBadge(word) }
        Icon(
            imageVector: chevronIcon,
            contentDescription: nil,
            modifier: Modifier.empty.padding(start: 2),
            tint: colors.onSurfaceVariant
        )
    }
}

/// The row's lines: the title, what stands below it, and a status too long for that line.
@Composable
private func RowText(
    _ line: AnnotatedString,
    below: String,
    last: String,
    cutsMiddle: Bool,
    _ modifier: Modifier = .empty
) {
    let colors = MaterialThemeValues.colorScheme
    Column(modifier, verticalArrangement: .spacedBy(2)) {
        Text(line, size: 16, lineHeight: .sp(21), overflow: .ellipsis, maxLines: 2)
        if !below.isEmpty {
            Text(
                below,
                size: 13,
                color: colors.onSurfaceVariant,
                lineHeight: .sp(18),
                overflow: cutsMiddle ? .middleEllipsis : .ellipsis,
                softWrap: false,
                maxLines: 1
            )
        }
        if !last.isEmpty {
            Text(
                last,
                size: 13,
                color: colors.onSurfaceVariant,
                lineHeight: .sp(18),
                overflow: .ellipsis,
                maxLines: 2
            )
        }
    }
}

@Composable
private func StatusBadge(_ word: String) {
    let colors = MaterialThemeValues.colorScheme
    Text(
        word,
        modifier: Modifier.empty
            .padding(start: 8)
            .background(colors.secondaryContainer, shape: .rounded(percent: 50))
            .padding(horizontal: 8, vertical: 3),
        size: 12,
        fontWeight: .semibold,
        color: colors.onSecondaryContainer,
        maxLines: 1
    )
}

/// The title, then the place in grey: a line that is too long loses the place first.
private func titleLine(_ title: String, _ place: String, _ grey: Color) -> AnnotatedString {
    let builder = AnnotatedString.Builder()
    builder.withStyle(SpanStyle(fontWeight: .medium)) { $0.append(materialPlainSymbols(title)) }
    if !place.isEmpty {
        builder.withStyle(SpanStyle(color: grey, fontSize: .sp(14))) { $0.append("  " + place) }
    }
    return builder.toAnnotatedString()
}
