import CorePresenter
import CoreUI
import DataRexApi
import SwiftMultiplatform
import SwiftMultiplatformRuntime

/// iPhone, iPad and Mac: a short grouped form and a large Start button.
@Composable
func NewTerminalScreen(_ screen: Screen<NewTerminalState, NewTerminalEvent>) {
    let state = screen.state, send = screen.eventSink
    let colors = LocalColorScheme.current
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
            ProgramChips(state.suggestions, chosen: state.command) { send(.commandChanged($0)) }
        }
        Section("Directory", footer: "On the server. Leave it empty for the home directory.") {
            TextField("~/code/my-project", text: Binding(get: { state.directory }, set: { send(.directoryChanged($0)) }), keyboardOptions: plain)
        }
        if !state.problem.isEmpty {
            Text(state.problem, modifier: Modifier.empty.fillMaxWidth().padding(horizontal: 32), size: 14, color: colors.red)
        }
        Button("Start", modifier: Modifier.empty.fillMaxWidth().padding(horizontal: 16), style: .borderedProminent, controlSize: .large,
               isLoading: state.isStarting, borderShape: .capsule) { send(.startClicked) }
    }
}

@Composable
private func ProgramChips(_ programs: [String], chosen: String, onChoose: @escaping (String) -> Void) {
    Row(Modifier.empty.fillMaxWidth().horizontalScroll(rememberScrollState()).padding(horizontal: 12, vertical: 10), horizontalArrangement: .spacedBy(8)) {
        for program in programs {
            key(program) { ProgramChip(program, isChosen: program == chosen) { onChoose(program) } }
        }
    }
}

@Composable
private func ProgramChip(_ program: String, isChosen: Bool, onClick: @escaping () -> Void) {
    let colors = LocalColorScheme.current
    let look = programLook(RexTerminal(id: "", sessionId: "", windowId: "", program: program))
    Row(Modifier.empty.height(44).clip(.capsule).background(colors.tertiaryFill, shape: .capsule)
        .border(isChosen ? 2 : 0, isChosen ? colors.tint : .transparent, shape: .capsule)
        .clickable(role: .button, onClick).padding(start: 10, end: 14), horizontalArrangement: .spacedBy(8), verticalAlignment: .center) {
        ProgramGlyph(look, size: 24)
        Text(program, size: 16, color: colors.label, softWrap: false, maxLines: 1)
    }
}
