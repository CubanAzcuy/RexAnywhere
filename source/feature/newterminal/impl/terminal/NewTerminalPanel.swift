import CorePresenter
import CoreTerminalUI
import SwiftMultiplatformRuntime
import SwiftMultiplatformTerminal

@Composable
func NewTerminalPanel(_ state: NewTerminalState, _ send: EventSink<NewTerminalEvent>) {
    let focus = LocalPanelFocus.current
    let isActive = focus.side == .detail
    let isSession = state.sessionId == nil
    let start = { if !state.isStarting { send(.startClicked) } }
    /// Up and Down in the command go through the programs that are offered.
    let suggesting: (KeyEvent) -> Bool = { event in
        guard event.key == .up || event.key == .down, !state.suggestions.isEmpty else {
            return false
        }
        let at = state.suggestions.firstIndex(of: state.command)
        let count = state.suggestions.count
        let next =
            event.key == .down ? ((at ?? -1) + 1) % count : ((at ?? count) - 1 + count) % count
        send(.commandChanged(state.suggestions[next]))
        return true
    }

    BackHandler(enabled: isActive) { send(.backClicked) }
    Panel(
        isSession ? "New session" : "New tab",
        modifier: Modifier.fillMaxSize(),
        color: isActive ? .cyan : nil
    ) {
        key(isActive) {
            Column(Modifier.fillMaxSize()) {
                if !isActive {
                    Text("A new terminal is being set up.", style: .dim)
                } else {
                    Text("Command", style: .bold)
                    TextField(
                        state.command,
                        onValueChange: { send(.commandChanged($0)) },
                        modifier: Modifier
                            .fillMaxWidth()
                            .focusedWhenShown(),
                        placeholder: "empty for a shell",
                        onPreviewKey: suggesting,
                        onSubmit: start
                    )
                    Text(
                        "↑ ↓ " + state.suggestions.joined(separator: " · "),
                        style: .dim,
                        maxLines: 1
                    )
                    Spacer(Modifier.height(1))
                    Text("Folder", style: .bold)
                    TextField(
                        state.directory,
                        onValueChange: { send(.directoryChanged($0)) },
                        modifier: Modifier.fillMaxWidth(),
                        placeholder: "the server's usual one",
                        onSubmit: start
                    )
                    if isSession {
                        Spacer(Modifier.height(1))
                        Text("Session name", style: .bold)
                        TextField(
                            state.label,
                            onValueChange: { send(.labelChanged($0)) },
                            modifier: Modifier.fillMaxWidth(),
                            placeholder: "none",
                            onSubmit: start
                        )
                    }
                    Spacer(Modifier.height(1))
                    if state.isStarting { Text("Starting…", color: .cyan) }
                    if !state.problem.isEmpty { Text(state.problem, color: .red, maxLines: 3) }
                    Spacer(Modifier.weight(1))
                    Text("enter start  tab next field  esc back", style: .dim, maxLines: 1)
                }
            }
        }
    }
}
