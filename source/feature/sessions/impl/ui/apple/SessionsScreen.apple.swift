import CorePresenter
import CoreUI
import DataRexApi
import SwiftMultiplatform
import SwiftMultiplatformRuntime

/// iPhone, iPad and Mac: a section for each session, a row for each terminal. Nothing moves when a terminal needs you: the line at the top
/// counts them and goes to the first.
@Composable
func SessionsScreen(_ screen: Screen<SessionsState, SessionsEvent>) {
    let state = screen.state, send = screen.eventSink
    NavigationTitle("Sessions")
    ToolbarItem(placement: .topBarLeading) { ToolbarButton("Servers", systemImage: "server.rack") { send(.serversClicked) } }
    ToolbarItem(placement: .topBarTrailing) { ToolbarButton("New Session", systemImage: "plus") { send(.newClicked(sessionId: nil)) } }
    List {
        let problem = linkText(state.link)
        if !problem.isEmpty {
            Section { ListRow(title: problem, systemImage: "wifi.exclamationmark", iconColor: LocalColorScheme.current.orange) }
        }
        if !state.needingYou.isEmpty {
            Section {
                ListRow(title: state.needingYou.count == 1 ? "1 terminal needs you" : "\(state.needingYou.count) terminals need you",
                        subtitle: state.needingYou.first.map { $0.name }, systemImage: "exclamationmark.bubble.fill", iconColor: LocalColorScheme.current.orange,
                        showsChevron: true, onClick: { send(.needsYouClicked) })
            }
        }
        for session in state.sessions {
            key(session.id) { SessionSection(session, send) }
        }
        if state.sessions.isEmpty, problem.isEmpty {
            Section { ListRow(title: "No sessions yet", subtitle: "Start one with the plus button.") }
        }
    }
}

@Composable
private func SessionSection(_ session: RexSession, _ send: EventSink<SessionsEvent>) {
    Section(session.label) {
        for window in session.windows {
            for terminal in window.terminals {
                key(terminal.id) { TerminalRow(terminal) { send(.terminalClicked(terminal)) } }
            }
        }
        ContextMenu(items: [MenuItem("Close Session", systemImage: "trash", role: .destructive) { send(.closeSessionClicked(session)) }]) {
            ListRow(title: "New Tab", systemImage: "plus", titleColor: LocalColorScheme.current.tint, onClick: { send(.newClicked(sessionId: session.id)) })
        }
    }
}
