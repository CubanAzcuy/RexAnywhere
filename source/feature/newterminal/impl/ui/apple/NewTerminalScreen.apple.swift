import CorePresenter
import CoreUI
import DataRexApi
import Foundation
import SwiftMultiplatform
import SwiftMultiplatformCupertino
import SwiftMultiplatformRuntime

/// iPhone, iPad and Mac: a short grouped form and a large Start button.
@Composable
func NewTerminalScreen(_ screen: Screen<NewTerminalState, NewTerminalEvent>) {
    let state = screen.state, send = screen.eventSink
    let colors = LocalColorScheme.current, column = LocalAppColumn.current
    let plain = KeyboardOptions(capitalization: .none, autoCorrectEnabled: false)
    NavigationTitle(state.sessionId == nil ? "New Session" : "New Tab", displayMode: .inline)
    GroupedPage {
        if state.sessionId == nil {
            CardGroup("Name", footer: "Leave it empty and Rex chooses one.") {
                CardField("quiet-meadow", text: state.label, keyboardOptions: plain, onChange: { send(.labelChanged($0)) })
            }
        }
        CardGroup("Program", footer: "Leave it empty for a shell.") {
            CardField("claude", text: state.command, keyboardOptions: plain, onChange: { send(.commandChanged($0)) })
            Hairline()
            ProgramChips(state.suggestions, chosen: state.command) { send(.commandChanged($0)) }
        }
        CardGroup("Directory", footer: "On the server. Leave it empty for the home directory.") {
            CardField("~/code/my-project", text: state.directory, keyboardOptions: plain, onChange: { send(.directoryChanged($0)) })
        }
        if !state.problem.isEmpty {
            Text(state.problem, modifier: Modifier.empty.padding(horizontal: 16), size: 14, color: colors.red)
        }
        WideButton("Start", isLoading: state.isStarting) { send(.startClicked) }
        // Beside the list there is no back button.
        if column == .detail {
            Box(Modifier.empty.fillMaxWidth(), contentAlignment: .center) {
                Button("Cancel", style: .borderless) { send(.backClicked) }
            }
        }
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
    Row(Modifier.empty.height(GroupedSize.chip).clip(.capsule).background(colors.tertiaryFill, shape: .capsule)
        .border(isChosen ? 2 : 0, isChosen ? colors.tint : .transparent, shape: .capsule)
        .clickable(role: .button, onClick).padding(start: 10, end: 14), horizontalArrangement: .spacedBy(8), verticalAlignment: .center) {
        ProgramGlyph(look, size: GroupedSize.chipIcon)
        Text(program, size: GroupedSize.text, color: colors.label, softWrap: false, maxLines: 1)
    }
}
