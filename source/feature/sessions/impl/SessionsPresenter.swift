import CoreNavigation
import CorePresenter
import DataRexApi
import DataServersApi
import FeatureNewTerminalApi
import FeaturePaneApi
import FeatureServersApi
import SafeDI
import SwiftMultiplatformRuntime

/// The home screen. It keeps nothing: what is on the server is the repository's, which follows the server's events.
@Instantiable
public struct SessionsPresenter: Presenter, Instantiable {
    @Received private let rex: any RexRepository
    @Received private let servers: any ServersRepository
    @Received private let toaster: Toaster

    public init(rex: any RexRepository, servers: any ServersRepository, toaster: Toaster) {
        self.rex = rex
        self.servers = servers
        self.toaster = toaster
    }

    @Composable
    public func present(navigator: any Navigator) -> Screen<SessionsState, SessionsEvent> {
        let closingId = rememberRetained { mutableStateOf(String?.none) }
        let closingTerminalId = rememberRetained { mutableStateOf(String?.none) }
        let eventSink = rememberEventSink { (event: SessionsEvent) in
            switch event {
            case .terminalClicked(let terminal): navigator.push(Pane(terminalId: terminal.id))
            case .needsYouClicked: if let first = rex.snapshot.needingYou.first { navigator.push(Pane(terminalId: first.id)) }
            case .newClicked(let sessionId): navigator.push(NewTerminal(sessionId: sessionId))
            case .closeSessionClicked(let session): closingId.value = session.id
            case .closeSessionConfirmed:
                if let session = rex.snapshot.sessions.first(where: { $0.id == closingId.value }) { close(session) }
                closingId.value = nil
            case .closeSessionDismissed: closingId.value = nil
            case .closeTerminalClicked(let terminal): closingTerminalId.value = terminal.id
            case .closeTerminalConfirmed:
                if let id = closingTerminalId.value, let terminal = rex.snapshot.terminal(id) { close(terminal) }
                closingTerminalId.value = nil
            case .closeTerminalDismissed: closingTerminalId.value = nil
            case .tabRenamed(let window, let sessionId, let label): rename(window, in: sessionId, to: label)
            case .serversClicked: navigator.push(Servers())
            }
        }
        let snapshot = rex.snapshot, address = servers.current
        let serverName = servers.all.first { $0.address == address }?.title ?? address.map { SavedServer(address: $0).shown } ?? ""
        // The session as it is now, so the question counts its terminals right; gone, and there is nothing to ask.
        let closing = snapshot.sessions.first { $0.id == closingId.value }
        let closingTerminal = closingTerminalId.value.flatMap { snapshot.terminal($0) }
        return Screen(SessionsState(link: rex.link, sessions: snapshot.sessions, needingYou: snapshot.needingYou, serverName: serverName, closing: closing, closingTerminal: closingTerminal), eventSink)
    }

    /// The repository's connection outlives the screen, so this needs no effect of the screen's.
    private func close(_ session: RexSession) {
        Task { @MainActor in
            do { try await rex.close(session: session.id) } catch { if let problem = problem(error) { toaster.show(problem) } }
        }
    }

    private func rename(_ window: RexWindow, in sessionId: String, to label: String) {
        Task { @MainActor in
            do { try await rex.rename(window: window, in: sessionId, to: label) } catch { if let problem = problem(error) { toaster.show(problem) } }
        }
    }

    private func close(_ terminal: RexTerminal) {
        Task { @MainActor in
            do { try await rex.close(terminal) } catch { if let problem = problem(error) { toaster.show(problem) } }
        }
    }
}
