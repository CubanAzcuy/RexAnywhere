import CorePresenter
import CorePrompts
import CoreUI
import DataRexApi
import SwiftMultiplatform
import SwiftMultiplatformRuntime

/// iPhone, iPad and Mac: the terminal's text fills the screen and stays at its end; below it the question's answers as buttons, the keys a
/// phone lacks, and a field for the reply, which rise with the keyboard.
@Composable
func PaneScreen(_ screen: Screen<PaneState, PaneEvent>) {
    let state = screen.state, send = screen.eventSink
    NavigationTitle(state.terminal?.name ?? "Terminal", displayMode: .inline)
    ToolbarItem(placement: .topBarTrailing) {
        Menu(items: [MenuItem("Close Terminal", systemImage: "xmark.circle", role: .destructive) { send(.closeClicked) }]) { Icon(systemName: "ellipsis.circle", contentDescription: "More") }
    }
    Column(Modifier.empty.fillMaxSize().imePadding()) {
        TerminalText(state.screen.text, Modifier.empty.weight(1).fillMaxWidth())
        Divider()
        if let prompt = state.prompt { PromptButtons(prompt, send) }
        KeysRow(state, send)
        ReplyRow(state, send)
    }
}

/// Monospaced, small enough for 80 columns to almost fit; wider lines scroll sideways. It follows the end unless the reader went up.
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
    Column(Modifier.empty.fillMaxWidth().padding(horizontal: 12, vertical: 8), verticalArrangement: .spacedBy(6)) {
        if !prompt.question.isEmpty { Text(prompt.question, style: LocalTypography.current.subheadline, fontWeight: .semiBold) }
        for option in prompt.options {
            key(option.number) {
                Button("\(option.number). \(option.text)", modifier: Modifier.empty.fillMaxWidth(), style: option.isPointed ? .borderedProminent : .bordered) { send(.optionClicked(option)) }
            }
        }
    }
}

@Composable
func KeysRow(_ state: PaneState, _ send: EventSink<PaneEvent>) {
    Row(Modifier.empty.fillMaxWidth().horizontalScroll(rememberScrollState()).padding(horizontal: 12, vertical: 6), horizontalArrangement: .spacedBy(6), verticalAlignment: .center) {
        for reply in state.quickGroups.flatMap(\.replies) {
            key(reply) { Button(reply, style: .bordered, controlSize: .small) { send(.quickReplyClicked(reply)) } }
        }
        for terminalKey in state.keys {
            key(terminalKey) { Button(terminalKey.label, style: .bordered, controlSize: .small) { send(.keyClicked(terminalKey)) } }
        }
    }
}

@Composable
func ReplyRow(_ state: PaneState, _ send: EventSink<PaneEvent>) {
    Row(Modifier.empty.fillMaxWidth().padding(start: 12, top: 4, end: 12, bottom: 12), horizontalArrangement: .spacedBy(8), verticalAlignment: .bottom) {
        TextField("Reply", text: Binding(get: { state.draft }, set: { send(.draftChanged($0)) }), style: .roundedBorder, modifier: Modifier.empty.weight(1), axis: .vertical)
        Button("Send", systemImage: "arrow.up", style: .borderedProminent, enabled: state.terminal != nil, isLoading: state.isSending) { send(.sendClicked) }
    }
}
