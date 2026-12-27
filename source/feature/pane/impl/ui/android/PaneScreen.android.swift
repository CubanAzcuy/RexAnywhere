import CorePresenter
import CorePrompts
import CoreUI
import DataRexApi
import SwiftMultiplatform
import SwiftMultiplatformRuntime

/// Android: Material 3. The terminal's text fills the screen; below it the question's answers as buttons, the keys a phone lacks, and a field
/// for the reply, which rise with the keyboard.
@Composable
func PaneScreen(_ screen: Screen<PaneState, PaneEvent>) {
    let state = screen.state, send = screen.eventSink
    Scaffold(topBar: { AppTopBar(state.terminal?.name ?? "Terminal", onBack: { send(.backClicked) }, actions: { TextButton(onClick: { send(.closeClicked) }) { Text("Close") } }) }) { bars in
        Column(Modifier.empty.fillMaxSize().padding(bars).imePadding()) {
            TerminalText(state.screen.text, Modifier.empty.weight(1).fillMaxWidth())
            if let prompt = state.prompt { PromptButtons(prompt, send) }
            KeysRow(state, send)
            ReplyRow(state, send)
        }
    }
}

/// Monospaced and small; wider lines scroll sideways. It follows the end unless the reader went up.
@Composable
func TerminalText(_ text: String, _ modifier: Modifier) {
    let down = rememberScrollState(), sideways = rememberScrollState()
    let follows = remember { mutableStateOf(true) }
    LaunchedEffect(text) { _ in
        if follows.value { down.scrollTo(down.maxValue) }
    }
    SideEffect { follows.value = down.maxValue - down.value < 40 }
    Box(modifier.background(Color(0xFF16181D)).verticalScroll(down).horizontalScroll(sideways).padding(8)) {
        Text(text.isEmpty ? " " : text, size: 11, fontDesign: .monospaced, color: Color(0xFFE6E6E6), softWrap: false)
    }
}

@Composable
func PromptButtons(_ prompt: Prompt, _ send: EventSink<PaneEvent>) {
    Column(Modifier.empty.fillMaxWidth().padding(horizontal: 12, vertical: 8), verticalArrangement: .spacedBy(4)) {
        if !prompt.question.isEmpty { Text(prompt.question, style: MaterialThemeValues.typography.titleSmall) }
        for option in prompt.options {
            key(option.number) {
                if option.isPointed {
                    Button(onClick: { send(.optionClicked(option)) }, modifier: Modifier.empty.fillMaxWidth()) { Text("\(option.number). \(option.text)") }
                } else {
                    FilledTonalButton(onClick: { send(.optionClicked(option)) }, modifier: Modifier.empty.fillMaxWidth()) { Text("\(option.number). \(option.text)") }
                }
            }
        }
    }
}

@Composable
func KeysRow(_ state: PaneState, _ send: EventSink<PaneEvent>) {
    Row(Modifier.empty.fillMaxWidth().horizontalScroll(rememberScrollState()).padding(horizontal: 8), horizontalArrangement: .spacedBy(6), verticalAlignment: .center) {
        for reply in state.quickGroups.flatMap(\.replies) {
            key(reply) { AssistChip(onClick: { send(.quickReplyClicked(reply)) }, label: { Text(reply) }) }
        }
        for terminalKey in state.keys {
            key(terminalKey) { AssistChip(onClick: { send(.keyClicked(terminalKey)) }, label: { Text(terminalKey.label) }) }
        }
    }
}

@Composable
func ReplyRow(_ state: PaneState, _ send: EventSink<PaneEvent>) {
    Row(Modifier.empty.fillMaxWidth().padding(start: 12, top: 4, end: 12, bottom: 12), horizontalArrangement: .spacedBy(8), verticalAlignment: .bottom) {
        OutlinedTextField(value: state.draft, onValueChange: { send(.draftChanged($0)) }, modifier: Modifier.empty.weight(1), placeholder: { Text("Reply") }, maxLines: 5)
        Button(onClick: { send(.sendClicked) }, enabled: state.terminal != nil && !state.isSending) { Text("Send") }
    }
}
