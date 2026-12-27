import CoreNavigation
import CorePresenter
import DataRexApi
import FeatureNewTerminalApi
import FeaturePaneApi
import SafeDI
import SwiftMultiplatformRuntime

/// Starts a shell, or a program in one, and opens its terminal.
@Instantiable
public struct NewTerminalPresenter: Presenter, Instantiable {
    @Forwarded private let key: NewTerminal
    @Received private let rex: any RexRepository

    public init(key: NewTerminal, rex: any RexRepository) {
        self.key = key
        self.rex = rex
    }

    @Composable
    public func present(navigator: any Navigator) -> Screen<NewTerminalState, NewTerminalEvent> {
        let state = rememberRetainedSaveable { NewTerminalState(sessionId: key.sessionId) }

        if state.value.isStarting {
            let asked = state.value
            StartedEffect(asked) {
                do {
                    let program = TerminalProgram(command: asked.command, directory: asked.directory)
                    let id: String
                    if let sessionId = asked.sessionId { id = try await rex.newWindow(in: sessionId, program) } else { id = try await rex.newSession(label: asked.label, program) }
                    guard !Task.isCancelled else { return }
                    state.update { $0.isStarting = false }
                    navigator.back()
                    navigator.push(Pane(terminalId: id))
                } catch {
                    guard !Task.isCancelled else { return }
                    state.update { $0.isStarting = false; $0.problem = problem(error) ?? "" }
                }
            }
        }

        let eventSink = rememberEventSink { (event: NewTerminalEvent) in
            switch event {
            case .labelChanged(let text): state.update { $0.label = text }
            case .commandChanged(let text): state.update { $0.command = text }
            case .directoryChanged(let text): state.update { $0.directory = text }
            case .startClicked: state.update { $0.isStarting = true; $0.problem = "" }
            case .backClicked: navigator.back()
            }
        }
        return Screen(state.value, eventSink)
    }
}
