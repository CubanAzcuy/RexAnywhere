import CorePresenter
import CoreUI
import DataRexApi
import Foundation
import SwiftMultiplatform
import SwiftMultiplatformCupertino
import SwiftMultiplatformRuntime

/// iPhone, iPad and Mac: the server's name, then a card of terminals for each session. Nothing moves when a terminal needs you: a round
/// button counts them and goes to the first.
@Composable
func SessionsScreen(_ screen: Screen<SessionsState, SessionsEvent>) {
    CloseSessionQuestion(screen.state.closing, screen.eventSink)
    CloseTerminalQuestion(
        screen.state.closingTerminal,
        onClose: { screen.eventSink(.closeTerminalConfirmed) },
        onCancel: { screen.eventSink(.closeTerminalDismissed) }
    )
    #if DEBUG
        DebugCloseQuestion(screen.state, screen.eventSink)
    #endif
    #if targetEnvironment(macCatalyst)
        // A narrow window: the hidden bar's room is taken back, under the window's title bar.
        if LocalAppColumn.current == .list {
            SessionsSidebar(screen)
        } else {
            FillHiddenBar { SessionsPage(screen) }
        }
    #else
        if LocalAppColumn.current == .list { SessionsSidebar(screen) } else { SessionsPage(screen) }
    #endif
}

/// Asks before a session and everything in it is ended. The last session asked about is kept, so that the words stay while the alert fades.
@Composable
private func CloseSessionQuestion(_ closing: RexSession?, _ send: EventSink<SessionsEvent>) {
    let asked = remember { mutableStateOf(RexSession?.none) }
    if let closing, asked.value != closing { asked.value = closing }
    let session = closing ?? asked.value
    let count = session?.terminals.count ?? 0
    // The buttons say what happens: closing the alert by itself must not say "no" before "Close" has said yes.
    Alert(
        "Close session \(session?.label ?? "")?",
        isPresented: Binding(get: { closing != nil }, set: { _ in }),
        message: count == 0
            ? "It ends for everyone who has it open."
            : count == 1
                ? "Its terminal and the program in it end."
                : "Its \(count) terminals and the programs in them end.",
        actions: [
            AlertAction("Close", role: .destructive) { send(.closeSessionConfirmed) },
            .cancel { send(.closeSessionDismissed) }
        ]
    )
}

@Composable
private func SessionsPage(_ screen: Screen<SessionsState, SessionsEvent>) {
    let state = screen.state, send = screen.eventSink
    let colors = LocalColorScheme.current
    NavigationBarHidden(true)
    Box(Modifier.empty.fillMaxSize()) {
        PageGround(colors.groupedBackground)
        Column(
            Modifier.empty
                .fillMaxSize()
                .statusBarsPadding()
        ) {
            SessionsHeader(
                state.serverName.isEmpty ? "Rex" : state.serverName,
                note: state.sessions.isEmpty ? "" : linkText(state.link),
                send
            )
            SessionList(state, send)
        }
        if !state.needingYou.isEmpty {
            NeedsYouButton(state.needingYou.count) { send(.needsYouClicked) }
        }
    }
}

@Composable
private func SessionsHeader(_ serverName: String, note: String, _ send: EventSink<SessionsEvent>) {
    let colors = LocalColorScheme.current
    Row(
        Modifier.empty
            .fillMaxWidth()
            .padding(start: 20, top: 4, end: 12, bottom: 4),
        horizontalArrangement: .spacedBy(10),
        verticalAlignment: .center
    ) {
        Icon(
            systemName: "server.rack",
            contentDescription: nil,
            pointSize: 19,
            weight: .semibold,
            tint: colors.label
        )
        // A lost connection is said here, under the name: a line of its own in the list would push the rows down under the finger.
        Column(Modifier.empty.weight(1)) {
            Text(
                serverName,
                size: 20,
                fontWeight: .semiBold,
                color: colors.label,
                overflow: .ellipsis,
                softWrap: false,
                maxLines: 1
            )
            if !note.isEmpty {
                Text(
                    note,
                    size: 12,
                    color: colors.orange,
                    overflow: .ellipsis,
                    softWrap: false,
                    maxLines: 1
                )
            }
        }
        Menu(items: [
            MenuItem("New Session", systemImage: "plus") { send(.newClicked(sessionId: nil)) },
            MenuItem("Servers", systemImage: "server.rack") { send(.serversClicked) }
        ]) {
            RoundFace(
                "ellipsis",
                label: "More",
                background: colors.secondaryGroupedBackground,
                tint: colors.label
            )
        }
    }
}

@Composable
private func SessionList(_ state: SessionsState, _ send: EventSink<SessionsEvent>) {
    let problem = linkText(state.link)
    // The last row can be scrolled clear of the button, which is 62 high and stands 8 above the home indicator, with a little air between.
    let below = state.needingYou.isEmpty
        ? 100 : WindowInsets.navigationBars.asPaddingValues().bottom + 62 + 8 + 12
    LazyColumn(
        Modifier.empty.fillMaxSize(),
        contentPadding: EdgeInsets(top: 4, bottom: below),
        horizontalAlignment: .center
    ) { scope in
        if !problem.isEmpty, state.sessions.isEmpty {
            scope.item(key: "problem") { ProblemBanner(problem) }
        }
        scope.items(state.sessions, key: { $0.id }) { session in
            SessionSection(session, send)
        }
        if state.sessions.isEmpty, problem.isEmpty {
            scope.item(key: "empty") { NoSessions { send(.newClicked(sessionId: nil)) } }
        }
    }
}

/// The widest a card gets on an iPad.
private let contentWidth: CGFloat = 700

@Composable
private func ProblemBanner(_ problem: String) {
    let colors = LocalColorScheme.current
    Box(
        Modifier.empty
            .widthIn(max: contentWidth)
            .padding(horizontal: 16, vertical: 6)
    ) {
        Card {
            Row(
                Modifier.empty
                    .fillMaxWidth()
                    .padding(14),
                horizontalArrangement: .spacedBy(12),
                verticalAlignment: .center
            ) {
                Icon(
                    systemName: "exclamationmark.triangle.fill",
                    contentDescription: nil,
                    pointSize: 20,
                    tint: colors.orange
                )
                Text(problem, modifier: Modifier.empty.weight(1), size: 15, color: colors.label)
            }
        }
    }
}

@Composable
private func SessionSection(_ session: RexSession, _ send: EventSink<SessionsEvent>) {
    Column(
        Modifier.empty
            .widthIn(max: contentWidth)
            .padding(horizontal: 16)
    ) {
        SessionHeading(session, send)
        if !session.terminals.isEmpty {
            SessionCard(
                session.terminals,
                onClick: { send(.terminalClicked($0)) },
                onClose: { send(.closeTerminalClicked($0)) }
            )
        }
    }
}

@Composable
private func SessionHeading(_ session: RexSession, _ send: EventSink<SessionsEvent>) {
    let colors = LocalColorScheme.current
    ContextMenu(items: [
        MenuItem("New Tab", systemImage: "plus") { send(.newClicked(sessionId: session.id)) },
        MenuItem("Close Session", systemImage: "trash", role: .destructive) {
            send(.closeSessionClicked(session))
        }
    ]) {
        Row(
            Modifier.empty
                .fillMaxWidth()
                .padding(start: 6, top: 10, bottom: 2),
            verticalAlignment: .center
        ) {
            Text(
                session.label,
                modifier: Modifier.empty.weight(1),
                size: 15,
                fontWeight: .semiBold,
                color: colors.secondaryLabel,
                overflow: .ellipsis,
                softWrap: false,
                maxLines: 1
            )
            Box(
                Modifier.empty
                    .size(44)
                    .clip(.circle)
                    .clickable(role: .button) { send(.newClicked(sessionId: session.id)) },
                contentAlignment: .center
            ) {
                Icon(
                    systemName: "plus.circle",
                    contentDescription: "New Tab in \(session.label)",
                    pointSize: 21,
                    tint: colors.secondaryLabel
                )
            }
        }
    }
}

@Composable
private func NoSessions(onNew: @escaping () -> Void) {
    let colors = LocalColorScheme.current
    Column(
        Modifier.empty
            .fillMaxWidth()
            .padding(start: 32, top: 120, end: 32),
        verticalArrangement: .spacedBy(14),
        horizontalAlignment: .center
    ) {
        Icon(
            systemName: "terminal",
            contentDescription: nil,
            pointSize: 52,
            tint: colors.secondaryLabel
        )
        Text("No sessions yet", size: 20, fontWeight: .semiBold, color: colors.label)
        Button(
            "New Session",
            style: .borderedProminent,
            controlSize: .large,
            borderShape: .capsule,
            onClick: onNew
        )
    }
}

@Composable
private func NeedsYouButton(_ count: Int, onClick: @escaping () -> Void) {
    let colors = LocalColorScheme.current
    Box(
        Modifier.empty
            .fillMaxSize()
            .navigationBarsPadding()
            .padding(end: 20, bottom: 8),
        contentAlignment: .bottomEnd
    ) {
        Box(Modifier.empty.size(62)) {
            RoundButton(
                "eye.fill",
                label: "\(count) need you",
                background: colors.tint,
                tint: .white,
                modifier: Modifier.empty
                    .align(.bottomStart)
                    .shadow(8, shape: .circle, color: Color(0x40000000)),
                size: 56,
                pointSize: 22,
                onClick: onClick
            )
            Box(
                Modifier.empty
                    .align(.topEnd)
                    .defaultMinSize(minWidth: 22, minHeight: 22)
                    .background(colors.red, shape: .capsule),
                contentAlignment: .center
            ) {
                Text(
                    "\(count)",
                    modifier: Modifier.empty.padding(horizontal: 6),
                    size: 13,
                    fontWeight: .bold,
                    color: .white
                )
            }
        }
    }
}

#if DEBUG
    /// For a check without touching: `REX_CLOSE=name` asks whether to close the session with that label. It only asks; nothing answers.
    @Composable
    private func DebugCloseQuestion(_ state: SessionsState, _ send: EventSink<SessionsEvent>) {
        let session = state.sessions.first {
            $0.label == ProcessInfo.processInfo.environment["REX_CLOSE"]
        }
        LaunchedEffect(session?.id) { _ in if let session { send(.closeSessionClicked(session)) } }
    }
#endif
