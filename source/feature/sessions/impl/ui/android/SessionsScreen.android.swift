import CorePresenter
import CoreUI
import DataRexApi
import SwiftMultiplatform
import SwiftMultiplatformRuntime

/// Android: Material 3. A heading for each session, a row for each terminal; nothing moves when one needs you.
@Composable
func SessionsScreen(_ screen: Screen<SessionsState, SessionsEvent>) {
    let state = screen.state, send = screen.eventSink
    let colors = MaterialThemeValues.colorScheme
    Scaffold(topBar: { AppTopBar("Sessions", actions: { TextButton(onClick: { send(.serversClicked) }) { Text("Servers") } }) },
             floatingActionButton: { FloatingActionButton(onClick: { send(.newClicked(sessionId: nil)) }) { Icon(imageVector: addIcon, contentDescription: "New session") } }) { bars in
        Column(Modifier.empty.fillMaxSize().padding(bars).verticalScroll(rememberScrollState())) {
            let problem = linkText(state.link)
            if !problem.isEmpty {
                Text(problem, modifier: Modifier.empty.fillMaxWidth().background(colors.errorContainer).padding(horizontal: 16, vertical: 12), color: colors.onErrorContainer)
            }
            if !state.needingYou.isEmpty {
                ListItem(onClick: { send(.needsYouClicked) }, supportingContent: { Text(state.needingYou[0].name, overflow: .ellipsis, maxLines: 1) },
                         colors: ListItemDefaults.colors(containerColor: colors.tertiaryContainer)) {
                    Text(state.needingYou.count == 1 ? "1 terminal needs you" : "\(state.needingYou.count) terminals need you")
                }
            }
            for session in state.sessions {
                key(session.id) { SessionGroup(session, send) }
            }
            if state.sessions.isEmpty, problem.isEmpty {
                Text("No sessions yet. Start one with the plus button.", modifier: Modifier.empty.padding(24), color: colors.onSurfaceVariant)
            }
            Box(Modifier.empty.height(88))          // room for the button
        }
    }
}

@Composable
private func SessionGroup(_ session: RexSession, _ send: EventSink<SessionsEvent>) {
    Row(Modifier.empty.fillMaxWidth().padding(start: 16, top: 16, end: 4), verticalAlignment: .center) {
        Text(session.label, modifier: Modifier.empty.weight(1), style: MaterialThemeValues.typography.titleSmall, color: MaterialThemeValues.colorScheme.primary)
        TextButton(onClick: { send(.newClicked(sessionId: session.id)) }) { Text("New tab") }
    }
    for terminal in session.terminals {
        key(terminal.id) { TerminalRow(terminal) { send(.terminalClicked(terminal)) } }
    }
    HorizontalDivider()
}
