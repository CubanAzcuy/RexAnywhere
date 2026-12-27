import CorePresenter
import CoreUI
import SwiftMultiplatform
import SwiftMultiplatformRuntime

/// Android: Material 3. A short form.
@Composable
func NewTerminalScreen(_ screen: Screen<NewTerminalState, NewTerminalEvent>) {
    let state = screen.state, send = screen.eventSink
    let plain = KeyboardOptions(capitalization: .none, autoCorrectEnabled: false)
    Scaffold(topBar: { AppTopBar(state.sessionId == nil ? "New session" : "New tab", onBack: { send(.backClicked) }) }) { bars in
        Column(Modifier.empty.fillMaxSize().padding(bars).verticalScroll(rememberScrollState()).padding(16), verticalArrangement: .spacedBy(12)) {
            if state.sessionId == nil {
                OutlinedTextField(value: state.label, onValueChange: { send(.labelChanged($0)) }, modifier: Modifier.empty.fillMaxWidth(), label: { Text("Name") },
                                  supportingText: { Text("Leave it empty and Rex chooses one.") }, keyboardOptions: plain, singleLine: true)
            }
            OutlinedTextField(value: state.command, onValueChange: { send(.commandChanged($0)) }, modifier: Modifier.empty.fillMaxWidth(), label: { Text("Program") },
                              supportingText: { Text("Leave it empty for a shell.") }, keyboardOptions: plain, singleLine: true)
            Row(Modifier.empty.fillMaxWidth().horizontalScroll(rememberScrollState()), horizontalArrangement: .spacedBy(8)) {
                for suggestion in state.suggestions {
                    key(suggestion) { AssistChip(onClick: { send(.commandChanged(suggestion)) }, label: { Text(suggestion) }) }
                }
            }
            OutlinedTextField(value: state.directory, onValueChange: { send(.directoryChanged($0)) }, modifier: Modifier.empty.fillMaxWidth(), label: { Text("Directory") },
                              supportingText: { Text(state.problem.isEmpty ? "On the server. Leave it empty for the home directory." : state.problem) },
                              isError: !state.problem.isEmpty, keyboardOptions: plain, singleLine: true)
            Button(onClick: { send(.startClicked) }, enabled: !state.isStarting) { Text(state.isStarting ? "Starting…" : "Start") }
        }
    }
}
