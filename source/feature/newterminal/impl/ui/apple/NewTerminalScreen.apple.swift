import CorePresenter
import CoreUI
import SwiftMultiplatform
import SwiftMultiplatformRuntime

/// iPhone, iPad and Mac: a short form.
@Composable
func NewTerminalScreen(_ screen: Screen<NewTerminalState, NewTerminalEvent>) {
    let state = screen.state, send = screen.eventSink
    let plain = KeyboardOptions(capitalization: .none, autoCorrectEnabled: false)
    NavigationTitle(state.sessionId == nil ? "New Session" : "New Tab", displayMode: .inline)
    List {
        if state.sessionId == nil {
            Section("Name", footer: "Leave it empty and Rex chooses one.") {
                TextField("quiet-meadow", text: Binding(get: { state.label }, set: { send(.labelChanged($0)) }), keyboardOptions: plain)
            }
        }
        Section("Program", footer: "Leave it empty for a shell.") {
            TextField("claude", text: Binding(get: { state.command }, set: { send(.commandChanged($0)) }), keyboardOptions: plain)
            Row(Modifier.empty.fillMaxWidth().horizontalScroll(rememberScrollState()), horizontalArrangement: .spacedBy(8)) {
                for suggestion in state.suggestions {
                    key(suggestion) { Button(suggestion, style: .bordered, controlSize: .small) { send(.commandChanged(suggestion)) } }
                }
            }
        }
        Section("Directory", footer: state.problem.isEmpty ? "On the server. Leave it empty for the home directory." : state.problem) {
            TextField("~/code/my-project", text: Binding(get: { state.directory }, set: { send(.directoryChanged($0)) }), keyboardOptions: plain)
        }
        Section { Button("Start", style: .borderless, isLoading: state.isStarting) { send(.startClicked) } }
    }
}
