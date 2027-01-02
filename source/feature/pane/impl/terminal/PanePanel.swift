import CorePresenter
import CorePrompts
import CoreTerminalUI
import CoreUI
import DataRexApi
import SwiftMultiplatformRuntime
import SwiftMultiplatformTerminal

/// The most rows of a full-screen program's own header that are kept above its text.
private let mostHeaderRows = 4

/// What has the keys at the bottom of the panel.
private enum PaneInput: Hashable {
    case readOnly, choices, reply, keys
}

private func paneInput(readOnly: Bool, showsKeys: Bool, asks: Bool) -> PaneInput {
    readOnly ? .readOnly : showsKeys ? .keys : asks ? .choices : .reply
}

@Composable
func PanePanel(_ state: PaneState, _ send: EventSink<PaneEvent>) {
    let focus = LocalPanelFocus.current, readOnly = LocalReadOnly.current
    let isActive = focus.side == .detail
    let scroll = remember { TerminalTextScroll() }
    let showsKeys = remember { mutableStateOf(false) }
    /// The reply field instead of the answers, while a question is shown.
    let repliesAnyway = remember { mutableStateOf(false) }
    let terminal = state.terminal
    let text = state.rows.isEmpty ? state.screen : state.rows
    let prompt = state.prompt
    let input = paneInput(
        readOnly: readOnly,
        showsKeys: showsKeys.value,
        asks: prompt != nil && !repliesAnyway.value
    )
    let reading = readingKeys(
        scroll,
        focus,
        hasEarlier: state.hasEarlier,
        isLoadingEarlier: state.isLoadingEarlier,
        send
    )

    // While the reader is back in the text, no row is taken from above them.
    LaunchedEffect(scroll.back == 0) { _ in send(.followingChanged(scroll.back == 0)) }

    PaneBack(isActive: isActive, hasPrompt: prompt != nil, focus, showsKeys, repliesAnyway)
    if isActive, !readOnly, terminal != nil { KeysShortcut(showsKeys) }

    Panel(
        terminal.map(terminalTitle) ?? "Terminal",
        modifier: Modifier.fillMaxSize(),
        color: isActive ? .cyan : nil
    ) {
        Column(Modifier.fillMaxSize()) {
            PaneHeading(state)
            PaneBody(
                isClosed: terminal == nil,
                link: state.link,
                header: state.header,
                text: text,
                scroll: scroll
            )
            if scroll.back > 0 { RowsBack(scroll.back) }
            PaneFoot(
                input,
                isActive: isActive,
                prompt: prompt,
                draft: state.draft,
                isSending: state.isSending,
                reading: reading,
                onReplyAnyway: { repliesAnyway.value = true },
                send
            )
        }
        if input == .keys, isActive { KeysAsked(state.keys, showsKeys, send) }
    }
}

@Composable
private func KeysShortcut(_ showsKeys: MutableState<Bool>) {
    Shortcut(.control("k"), "keys") { showsKeys.value = true }
}

/// The dialog of keys to send; it closes with the answer.
@Composable
private func KeysAsked(
    _ keys: [TerminalKey],
    _ showsKeys: MutableState<Bool>,
    _ send: EventSink<PaneEvent>
) {
    KeyChoices(keys) { key in
        showsKeys.value = false
        if let key { send(.keyClicked(key)) }
    }
}

@Composable
private func RowsBack(_ rows: Int) {
    Text("↑ \(rows) rows back · PgDn", color: .yellow, maxLines: 1)
}

/// What is typed, while the keys are elsewhere.
@Composable
private func DraftLine(_ draft: String) {
    if !draft.isEmpty { Text("› " + draft, style: .dim, maxLines: 1) }
}

/// PageUp and PageDown read back and forth; at the top, earlier text is asked for. Tab goes back to the tree.
private func readingKeys(
    _ scroll: TerminalTextScroll,
    _ focus: PanelFocus,
    hasEarlier: Bool,
    isLoadingEarlier: Bool,
    _ send: EventSink<PaneEvent>
) -> (KeyEvent) -> Bool {
    { event in
        switch event.key {
        case .pageUp:
            if scroll.isAtTop, hasEarlier, !isLoadingEarlier { send(.topReached) }
            scroll.handle(.pageUp)
        case .pageDown: scroll.handle(.pageDown)
        case .tab, .backTab: focus.toList()
        default: return false
        }
        return true
    }
}

/// Back closes the keys, then gives the question back, then goes to the tree.
@Composable
private func PaneBack(
    isActive: Bool,
    hasPrompt: Bool,
    _ focus: PanelFocus,
    _ showsKeys: MutableState<Bool>,
    _ repliesAnyway: MutableState<Bool>
) {
    BackHandler(enabled: isActive) {
        if showsKeys.value {
            showsKeys.value = false
        } else if repliesAnyway.value, hasPrompt {
            repliesAnyway.value = false
        } else {
            focus.toList()
        }
    }
}

/// The terminal's text, under the program's own header; a closed terminal says so.
@Composable
private func PaneBody(
    isClosed: Bool,
    link: RexLink,
    header: TerminalScreen,
    text: TerminalScreen,
    scroll: TerminalTextScroll
) {
    if isClosed {
        Text(
            link == .none || linkWords(link).isEmpty ? "This terminal is closed." : linkWords(link),
            modifier: Modifier.weight(1),
            style: .dim
        )
    } else {
        if !header.isEmpty {
            TerminalTextView(
                header,
                scroll: remember { TerminalTextScroll() },
                modifier: Modifier
                    .fillMaxWidth()
                    .height(min(mostHeaderRows, header.lines.count))
            )
        }
        TerminalTextView(
            text,
            scroll: scroll,
            modifier: Modifier
                .weight(1)
                .fillMaxWidth()
        )
    }
}

/// What is below the text: what takes the keys while the panel has them, else what is typed.
@Composable
private func PaneFoot(
    _ input: PaneInput,
    isActive: Bool,
    prompt: Prompt?,
    draft: String,
    isSending: Bool,
    reading: @escaping (KeyEvent) -> Bool,
    onReplyAnyway: @escaping () -> Void,
    _ send: EventSink<PaneEvent>
) {
    // A new node takes the keys when the panel gets them, and when what is asked changes.
    key(isActive, input) {
        if !isActive {
            DraftLine(draft)
        } else {
            PaneBottom(
                input,
                prompt: prompt,
                draft: draft,
                isSending: isSending,
                reading: reading,
                onReplyAnyway: onReplyAnyway,
                send
            )
        }
    }
}

/// What takes the keys at the bottom while the panel has them.
@Composable
private func PaneBottom(
    _ input: PaneInput,
    prompt: Prompt?,
    draft: String,
    isSending: Bool,
    reading: @escaping (KeyEvent) -> Bool,
    onReplyAnyway: @escaping () -> Void,
    _ send: EventSink<PaneEvent>
) {
    switch input {
    case .readOnly:
        Text(
            "Read only: replies are off.  PgUp PgDn read  esc back",
            modifier: Modifier
                .focusable(highlight: false)
                .focusedWhenShown()
                .onKeyEvent(reading),
            style: .dim,
            maxLines: 1
        )
    case .choices:
        if let prompt {
            PromptChoices(
                prompt,
                isSending: isSending,
                reading: reading,
                onReply: onReplyAnyway
            ) { send(.optionClicked($0)) }
        }
    case .reply, .keys:
        ReplyLine(
            draft: draft,
            isSending: isSending,
            isField: input == .reply,
            reading: reading,
            send
        )
        Text("enter send  ^K keys  PgUp PgDn read  esc back", style: .dim, maxLines: 1)
    }
}

@Composable
private func ReplyLine(
    draft: String,
    isSending: Bool,
    isField: Bool,
    reading: @escaping (KeyEvent) -> Bool,
    _ send: EventSink<PaneEvent>
) {
    Row(spacing: 1) {
        Text(isSending ? "…" : "›", color: .cyan)
        if isField {
            TextField(
                draft,
                onValueChange: { send(.draftChanged($0)) },
                modifier: Modifier
                    .weight(1)
                    .focusedWhenShown(),
                placeholder: "Reply, then Enter",
                onPreviewKey: reading,
                onSubmit: { send(.sendClicked) }
            )
        } else {
            Text(draft, modifier: Modifier.weight(1), style: .dim, maxLines: 1)
        }
    }
}

/// The program, where it runs and what it says of itself, in one line.
@Composable
private func PaneHeading(_ state: PaneState) {
    if let terminal = state.terminal {
        let mark = StatusMark(terminal)
        Row(spacing: 1) {
            Text(mark.glyph, color: mark.color)
            Text(
                [
                    state.sessionLabel, programLook(terminal).name, terminalPlace(terminal),
                    terminal.status?.message ?? ""
                ]
                .filter { !$0.isEmpty }
                .joined(separator: " · "),
                modifier: Modifier.weight(1),
                style: .dim,
                maxLines: 1
            )
            if !mark.word.isEmpty { Text(mark.word.lowercased(), color: mark.color, maxLines: 1) }
        }
    }
}

/// The question a program asks, with its answers to choose from: the arrows and Enter, or the answer's digit.
@Composable
private func PromptChoices(
    _ prompt: Prompt,
    isSending: Bool,
    reading: @escaping (KeyEvent) -> Bool,
    onReply: @escaping () -> Void,
    onPicked: @escaping (Prompt.Option) -> Void
) {
    let list = rememberListState()
    let options = prompt.options
    // The pointer starts where the program's own stands.
    LaunchedEffect(prompt.question) { _ in
        list.selected = options.firstIndex(where: \.isPointed) ?? 0
    }
    let keys: (KeyEvent) -> Bool = { event in
        if event.key == .up || event.key == .down {
            return list.handle(event.key, count: options.count)
        }
        if reading(event) { return true }
        switch event.key {
        case .enter: if options.indices.contains(list.selected) { onPicked(options[list.selected]) }
        case .character("r"): onReply()
        case .character(let digit):
            guard let number = digit.wholeNumberValue,
                let option = options.first(where: { $0.number == number })
            else { return false }
            onPicked(option)
        default: return false
        }
        return true
    }
    Column(Modifier.fillMaxWidth()) {
        Text(prompt.question, color: .yellow, style: .bold, maxLines: 3)
        SelectableList(
            options,
            id: \.number,
            state: list,
            modifier: Modifier
                .fillMaxWidth()
                .height(min(options.count, 9))
                .focusable(highlight: false)
                .focusedWhenShown()
                .onKeyEvent(keys)
        ) { option, isSelected in
            Row(spacing: 1) {
                Text("\(option.number).", style: .dim)
                Text(
                    option.text,
                    modifier: Modifier.weight(1),
                    style: isSelected ? .bold : [],
                    maxLines: 1
                )
            }
        }
        Text(
            isSending ? "sending…" : "enter answer  1-9 answer  r reply instead  esc back",
            style: .dim,
            maxLines: 1
        )
    }
}

/// The keys a reply field cannot type, to send one: nil when none was chosen.
@Composable
private func KeyChoices(_ keys: [TerminalKey], onChosen: @escaping (TerminalKey?) -> Void) {
    let list = rememberListState()
    let handler: (KeyEvent) -> Bool = { event in
        if list.handle(event.key, count: keys.count) { return true }
        switch event.key {
        case .enter: onChosen(keys.indices.contains(list.selected) ? keys[list.selected] : nil)
        case .escape: onChosen(nil)
        default: break
        }
        return true
    }
    Dialog("Send a key") {
        Column {
            SelectableList(
                Array(keys.enumerated()),
                id: \.offset,
                state: list,
                modifier: Modifier
                    .width(18)
                    .height(min(keys.count, 14))
                    .focusable(highlight: false)
                    .focusedWhenShown()
                    .onKeyEvent(handler)
            ) { key, isSelected in
                Text(key.element.label, style: isSelected ? .bold : [], maxLines: 1)
            }
            Text("enter send  esc close", style: .dim, maxLines: 1)
        }
    }
}
