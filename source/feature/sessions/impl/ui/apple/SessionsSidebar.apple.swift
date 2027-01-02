import CorePresenter
import CoreUI
import DataRexApi
import Foundation
import SwiftMultiplatform
import SwiftMultiplatformCupertino
import SwiftMultiplatformRuntime

/// The narrow list beside the open terminal (iPad; the Mac has `MacSidebar`): small headings, a line for each terminal, the open one marked, and a bar below.
@Composable
func SessionsSidebar(_ screen: Screen<SessionsState, SessionsEvent>) {
    let state = screen.state, send = screen.eventSink
    #if targetEnvironment(macCatalyst)
        MacSidebar(state, send)
    #else
        let colors = LocalColorScheme.current
        NavigationBarHidden(true)
        Box(Modifier.empty.fillMaxSize()) {
            PageGround(colors.groupedBackground)
            Box(
                Modifier.empty
                    .fillMaxSize()
                    .statusBarsPadding()
                    .navigationBarsPadding()
            ) { SidebarColumn(state, send) }
        }
    #endif
}

private let rowHeight: CGFloat = 44

@Composable
private func SidebarColumn(_ state: SessionsState, _ send: EventSink<SessionsEvent>) {
    let colors = LocalColorScheme.current
    let problem = linkText(state.link), openId = LocalOpenTerminalId.current
    Column(Modifier.empty.fillMaxSize()) {
        Row(
            Modifier.empty
                .fillMaxWidth()
                .padding(start: 16, top: 2, end: 12, bottom: 4),
            horizontalArrangement: .spacedBy(8),
            verticalAlignment: .center
        ) {
            Icon(
                systemName: "server.rack",
                contentDescription: nil,
                pointSize: 13,
                weight: .semibold,
                tint: colors.label
            )
            Text(
                state.serverName.isEmpty ? "Rex" : state.serverName,
                modifier: Modifier.empty.weight(1),
                size: 14,
                fontWeight: .semiBold,
                color: colors.label,
                overflow: .ellipsis,
                softWrap: false,
                maxLines: 1
            )
        }
        LazyColumn(
            Modifier.empty
                .weight(1)
                .fillMaxWidth(),
            contentPadding: EdgeInsets(start: 8, top: 0, end: 8, bottom: 8)
        ) { scope in
            if !problem.isEmpty, state.sessions.isEmpty {
                scope.item(key: "problem") { SidebarProblem(problem) }
            }
            for session in state.sessions {
                scope.item(key: "session " + session.id) {
                    SidebarHeading(
                        session,
                        needing: state.needingYou.filter { $0.sessionId == session.id }.count,
                        send
                    )
                }
                scope.items(session.terminals, key: { $0.id }) { terminal in
                    SidebarRow(terminal, isOpen: terminal.id == openId, send)
                }
            }
            if state.sessions.isEmpty, problem.isEmpty {
                scope.item(key: "empty") {
                    Text(
                        "No sessions yet",
                        modifier: Modifier.empty
                            .fillMaxWidth()
                            .padding(top: 24),
                        size: 13,
                        color: colors.secondaryLabel,
                        textAlign: .center
                    )
                }
            }
        }
        SidebarBar(
            needing: state.needingYou.count,
            note: state.sessions.isEmpty ? "" : problem,
            send
        )
    }
}

@Composable
private func SidebarProblem(_ problem: String) {
    let colors = LocalColorScheme.current
    Row(
        Modifier.empty
            .fillMaxWidth()
            .background(colors.tertiaryFill, shape: .continuous(9))
            .padding(10),
        horizontalArrangement: .spacedBy(8)
    ) {
        Icon(
            systemName: "exclamationmark.triangle.fill",
            contentDescription: nil,
            pointSize: 14,
            tint: colors.orange
        )
        Text(problem, modifier: Modifier.empty.weight(1), size: 13, color: colors.label)
    }
}

@Composable
private func SidebarHeading(_ session: RexSession, needing: Int, _ send: EventSink<SessionsEvent>) {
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
                .padding(start: 8, top: 10, bottom: 2),
            horizontalArrangement: .spacedBy(6),
            verticalAlignment: .center
        ) {
            Row(
                Modifier.empty.weight(1),
                horizontalArrangement: .spacedBy(6),
                verticalAlignment: .center
            ) {
                Text(
                    session.label,
                    modifier: Modifier.empty.weight(1, fill: false),
                    size: 13,
                    fontWeight: .semiBold,
                    color: colors.secondaryLabel,
                    overflow: .ellipsis,
                    softWrap: false,
                    maxLines: 1
                )
                if needing > 0 { CountCapsule(needing) }
            }
            SidebarButton("plus", label: "New Tab in \(session.label)") {
                send(.newClicked(sessionId: session.id))
            }
        }
    }
}

@Composable
private func CountCapsule(_ count: Int) {
    let colors = LocalColorScheme.current
    Box(
        Modifier.empty
            .defaultMinSize(minWidth: 18, minHeight: 18)
            .background(colors.tint, shape: .capsule),
        contentAlignment: .center
    ) {
        Text(
            "\(count)",
            modifier: Modifier.empty.padding(horizontal: 5),
            size: 12,
            fontWeight: .bold,
            color: .white
        )
    }
}

/// A symbol to click, faintly marked under the pointer.
@Composable
private func SidebarButton(_ systemName: String, label: String, onClick: @escaping () -> Void) {
    let colors = LocalColorScheme.current
    let source = remember { MutableInteractionSource() }
    let isHovered = source.collectIsHoveredAsState().value
    let shape = Shape.continuous(7)
    Box(
        Modifier.empty
            .size(28)
            .clip(shape)
            .background(isHovered ? colors.tertiaryFill : .transparent, shape: shape)
            .hoverable(source)
            .clickable(role: .button, onClick),
        contentAlignment: .center
    ) {
        Icon(
            systemName: systemName,
            contentDescription: label,
            pointSize: 14,
            weight: .medium,
            tint: colors.secondaryLabel
        )
    }
}

@Composable
private func SidebarRow(_ terminal: RexTerminal, isOpen: Bool, _ send: EventSink<SessionsEvent>) {
    let colors = LocalColorScheme.current
    let source = remember { MutableInteractionSource() }
    let isHovered = source.collectIsHoveredAsState().value
    let shape = Shape.continuous(9)
    let ground = isOpen
        ? colors.label.copy(alpha: 0.12)
        : isHovered ? colors.label.copy(alpha: 0.06) : Color.transparent
    let ring = colors.secondaryGroupedBackground
    ContextMenu(items: [
        MenuItem("Close Terminal", systemImage: "trash", role: .destructive) {
            send(.closeTerminalClicked(terminal))
        }
    ]) {
        Row(
            Modifier.empty
                .fillMaxWidth()
                .height(rowHeight)
                .clip(shape)
                .background(ground, shape: shape)
                .hoverable(source)
                .clickable(role: .tab) { send(.terminalClicked(terminal)) }
                .padding(horizontal: 8),
            horizontalArrangement: .spacedBy(9),
            verticalAlignment: .center
        ) {
            ProgramBadge(terminal, size: 22, ring: ring)
            Column(Modifier.empty.weight(1)) {
                TerminalTitleText(terminal, titleSize: 13, placeSize: 12, weight: .normal)
                if !terminalTask(terminal).isEmpty { TerminalTaskText(terminal, size: 12) }
            }
        }
    }
}

/// What is always at hand: a new session, the servers, and how many wait for you.
@Composable
private func SidebarBar(needing: Int, note: String, _ send: EventSink<SessionsEvent>) {
    let colors = LocalColorScheme.current
    Row(
        Modifier.empty
            .fillMaxWidth()
            .padding(start: 10, top: 6, end: 10, bottom: 8),
        horizontalArrangement: .spacedBy(4),
        verticalAlignment: .center
    ) {
        SidebarButton("plus.rectangle.on.rectangle", label: "New Session") {
            send(.newClicked(sessionId: nil))
        }
        SidebarButton("server.rack", label: "Servers") { send(.serversClicked) }
        // A lost connection is said here, where it moves no row.
        if note.isEmpty {
            Spacer(Modifier.empty.weight(1))
        } else {
            Text(
                note,
                modifier: Modifier.empty.weight(1),
                size: 12,
                color: colors.orange,
                overflow: .ellipsis,
                softWrap: false,
                maxLines: 1
            )
        }
        if needing > 0 {
            Row(
                Modifier.empty
                    .height(28)
                    .clip(.capsule)
                    .background(colors.tertiaryFill, shape: .capsule)
                    .clickable(role: .button) { send(.needsYouClicked) }
                    .padding(horizontal: 10),
                horizontalArrangement: .spacedBy(6),
                verticalAlignment: .center
            ) {
                Icon(
                    systemName: "eye.fill",
                    contentDescription: nil,
                    pointSize: 12,
                    tint: colors.tint
                )
                Text(
                    needing == 1 ? "1 needs you" : "\(needing) need you",
                    size: 13,
                    fontWeight: .semiBold,
                    color: colors.label,
                    softWrap: false,
                    maxLines: 1
                )
            }
        }
    }
}
