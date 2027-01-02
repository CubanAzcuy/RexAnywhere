import CorePresenter
import CoreUI
import DataRexApi
import SwiftMultiplatform
import SwiftMultiplatformMaterial3
import SwiftMultiplatformRuntime

/// Android and Linux: Material 3. A short form on cards, the usual programs as chips, and one wide button.
@Composable
func NewTerminalScreen(_ screen: Screen<NewTerminalState, NewTerminalEvent>) {
    let state = screen.state, send = screen.eventSink
    let plain = KeyboardOptions(capitalization: .none, autoCorrectEnabled: false)
    let colors = MaterialThemeValues.colorScheme
    Scaffold(topBar: {
        AppTopBar(
            state.sessionId == nil ? "New Session" : "New Tab",
            onBack: { send(.backClicked) }
        )
    }) { bars in
        Column(
            Modifier.empty
                .fillMaxSize()
                .padding(bars)
                .imePadding()
                .verticalScroll(rememberScrollState())
                .wrapContentWidth()
                .widthIn(max: 640)
                .padding(start: 16, top: 4, end: 16, bottom: 24),
            verticalArrangement: .spacedBy(20)
        ) {
            if state.sessionId == nil {
                FormField("Name", state.label, "Leave it empty and Rex chooses one.", plain) {
                    send(.labelChanged($0))
                }
            }
            Column(Modifier.empty.fillMaxWidth(), verticalArrangement: .spacedBy(8)) {
                FormField("Program", state.command, "Leave it empty for a shell.", plain) {
                    send(.commandChanged($0))
                }
                ProgramChoices(state.suggestions, command: state.command, send)
            }
            FormField(
                "Directory",
                state.directory,
                "On the server. Leave it empty for the home directory.",
                plain
            ) { send(.directoryChanged($0)) }
            if !state.problem.isEmpty {
                Text(
                    state.problem,
                    modifier: Modifier.empty.padding(horizontal: 16),
                    size: 14,
                    color: colors.error,
                    lineHeight: .sp(20)
                )
            }
            WideButton(state.isStarting ? "Starting…" : "Start", enabled: !state.isStarting) {
                send(.startClicked)
            }
        }
    }
}

/// A field on a card of its own, with what to know below it.
@Composable
private func FormField(
    _ label: String,
    _ value: String,
    _ help: String,
    _ options: KeyboardOptions,
    onChange: @escaping (String) -> Void
) {
    let colors = MaterialThemeValues.colorScheme
    let typed = rememberTyped(value, onChange: onChange)
    Column(Modifier.empty.fillMaxWidth(), verticalArrangement: .spacedBy(6)) {
        TextField(
            value: typed.text,
            onValueChange: { typed.type($0) },
            modifier: Modifier.empty.fillMaxWidth(),
            label: { Text(label) },
            keyboardOptions: options,
            singleLine: true,
            shape: .rounded(16),
            colors: TextFieldDefaults.colors(
                focusedContainerColor: colors.surfaceContainer,
                unfocusedContainerColor: colors.surfaceContainer,
                focusedIndicatorColor: .clear,
                unfocusedIndicatorColor: .clear
            )
        )
        Text(
            help,
            modifier: Modifier.empty.padding(horizontal: 16),
            size: 13,
            color: colors.onSurfaceVariant,
            lineHeight: .sp(18)
        )
    }
}

@Composable
private func ProgramChoices(
    _ suggestions: [String],
    command: String,
    _ send: EventSink<NewTerminalEvent>
) {
    FlowRow(Modifier.empty.fillMaxWidth(), horizontalArrangement: .spacedBy(8)) {
        for suggestion in suggestions {
            key(suggestion) {
                ProgramChip(suggestion, selected: command == suggestion) {
                    send(.commandChanged(suggestion))
                }
            }
        }
    }
}

@Composable
private func ProgramChip(_ program: String, selected: Bool, onClick: @escaping () -> Void) {
    let terminal = RexTerminal(id: "", sessionId: "", windowId: "", program: program)
    FilterChip(
        selected: selected,
        onClick: onClick,
        label: { Text(program, size: 15) },
        modifier: Modifier.empty.heightIn(min: 40),
        leadingIcon: {
            ProgramBadge(terminal, size: 22, behind: MaterialThemeValues.colorScheme.background)
        }
    )
}
