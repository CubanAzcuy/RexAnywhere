import CorePresenter
import CorePrompts
import CoreUI
import DataRexApi
import Foundation
import SwiftMultiplatform
import SwiftMultiplatformCupertino
import SwiftMultiplatformRuntime

/// The key of an effect that runs once.
private let once = true

/// iPhone, iPad and Mac: the terminal, dark and edge to edge, under a small title bar; below it the program's question, then the keys and a
/// field for the reply, which rise with the keyboard.
@Composable
func PaneScreen(_ screen: Screen<PaneState, PaneEvent>) {
    let state = screen.state, send = screen.eventSink
    NavigationBarHidden(true)
    let barGround = terminalStatusBar()
    #if DEBUG
        DebugPaneStart(send)
        DebugHistoryDump(state)
    #endif
    CloseTerminalQuestion(
        state.closingTerminal,
        onClose: { send(.closeConfirmed) },
        onCancel: { send(.closeDismissed) }
    )
    DarkTheme { PanePage(state, barGround: barGround, send) }
}

@Composable
private func PanePage(_ state: PaneState, barGround: Color?, _ send: EventSink<PaneEvent>) {
    #if targetEnvironment(macCatalyst)
        // The Mac's panel has no bar of the system's above it to take back.
        if LocalAppColumn.current == .detail {
            MacPaneDetail(state, send)
        } else {
            PaneFullPage(state, barGround: barGround, send)
        }
    #else
        PaneFullPage(state, barGround: barGround, send)
    #endif
}

@Composable
private func PaneFullPage(_ state: PaneState, barGround: Color?, _ send: EventSink<PaneEvent>) {
    FillHiddenBar {
        Box(Modifier.empty.fillMaxSize()) {
            PageGround(terminalGround(state.screen))
            if let barGround { AbovePageGround(barGround) }
            if LocalAppColumn.current == .detail {
                PaneDetail(state, send)
            } else {
                PanePhonePage(state, send)
            }
        }
    }
}

@Composable
private func PanePhonePage(_ state: PaneState, _ send: EventSink<PaneEvent>) {
    Column(
        Modifier.empty
            .fillMaxSize()
            .imePadding()
    ) {
        PaneTopBar(state, send)
        // The question gets only what the bars leave, and scrolls in it: a tall one must not push the reply under the keyboard.
        Column(
            Modifier.empty
                .weight(1)
                .fillMaxWidth()
        ) {
            Box(
                Modifier.empty
                    .weight(1)
                    .fillMaxWidth()
            ) {
                TerminalView(
                    terminalHistory(state),
                    wraps: state.wraps,
                    modifier: Modifier.empty.fillMaxSize(),
                    onTopReached: { send(.topReached) },
                    onEndReached: { send(.endReached) },
                    onFollowingChanged: { send(.followingChanged($0)) },
                    hasEndButton: !state.scrollsHistory,
                    onLongPress: { send(.selectTextClicked) }
                )
                if state.isBlank { BlankTerminalHint(Modifier.empty.align(.center)) }
                if state.scrollsHistory {
                    ScrollControl(state, send, Modifier.empty.align(.bottomEnd))
                }
            }
            if let prompt = state.prompt { QuestionCard(prompt, state.terminal, send) }
        }
        PaneBottomBar(state, send)
    }
}

/// Stands in the middle of a terminal that has no text, so that it does not look broken.
@Composable
func BlankTerminalHint(_ modifier: Modifier = .empty) {
    Text("Nothing here yet", modifier: modifier, size: 15, color: TerminalChrome.secondary)
}

#if DEBUG
    /// For screenshots and checks without touching: `REX_TRAY=keys|quick` opens a tray, `REX_WRAP=off` stops wrapping, `REX_REPLY=text` sends it
    /// as a typed reply and `REX_KEY=c` presses Ctrl with that letter. `REX_PAGES=up,up,down,latest` presses the scroll buttons, two seconds
    /// apart. Only for a terminal that is yours to write to.
    @Composable
    private func DebugPaneStart(_ send: EventSink<PaneEvent>) {
        LaunchedEffect(once) { _ in
            let environment = ProcessInfo.processInfo.environment
            if let tray = environment["REX_TRAY"].flatMap(PaneTray.init(rawValue:)) {
                send(.trayClicked(tray))
            }
            if environment["REX_WRAP"] == "off" { send(.wrapToggled) }
            if let reply = environment["REX_REPLY"] {
                send(.draftChanged(reply))
                send(.sendClicked)
            }
            if let letter = environment["REX_KEY"]?.first { send(.keyClicked(TerminalKey(letter))) }
            for page in (environment["REX_PAGES"] ?? "").split(separator: ",") {
                try? await Task.sleep(nanoseconds: 2_000_000_000)
                send(page == "up" ? .olderClicked : page == "down" ? .newerClicked : .latestClicked)
            }
        }
    }

    /// `REX_DUMP=file` writes the rows of the list there at each change, to check them.
    @Composable
    private func DebugHistoryDump(_ state: PaneState) {
        LaunchedEffect(state.rows) { _ in
            guard let path = ProcessInfo.processInfo.environment["REX_DUMP"] else { return }
            try? state.rows.text.write(toFile: path, atomically: true, encoding: .utf8)
        }
    }
#endif

@Composable
private func PaneTopBar(_ state: PaneState, _ send: EventSink<PaneEvent>) {
    let button = Color(0xFF232833)
    Row(
        Modifier.empty
            .fillMaxWidth()
            .statusBarsPadding()
            .padding(horizontal: 12, vertical: 6),
        horizontalArrangement: .spacedBy(10),
        verticalAlignment: .center
    ) {
        RoundButton("chevron.left", label: "Back", background: button, tint: .white, pointSize: 19)
        { send(.backClicked) }
        if let terminal = state.terminal {
            ProgramBadge(terminal, size: 30, ring: terminalGround(state.screen))
            Column(Modifier.empty.weight(1), verticalArrangement: .spacedBy(1)) {
                TerminalTitleText(terminal, titleSize: 16, placeSize: 14)
                // A lost link is said here too: the terminal stands still until it is back.
                let problem = linkText(state.link)
                let task = problem.isEmpty ? textPresentation(terminalTask(terminal)) : ""
                let below = [task, state.sessionLabel, problem]
                    .filter { !$0.isEmpty }
                    .joined(separator: "  ·  ")
                if !below.isEmpty {
                    Text(
                        below,
                        size: 13,
                        color: TerminalChrome.secondary,
                        overflow: .ellipsis,
                        softWrap: false,
                        maxLines: 1
                    )
                }
            }
        } else {
            let problem = linkText(state.link)
            Text(
                problem.isEmpty ? "Terminal" : problem,
                modifier: Modifier.empty.weight(1),
                size: 15,
                color: TerminalChrome.secondary,
                maxLines: 2
            )
        }
        Menu(items: [
            MenuItem("Select Text", systemImage: "selection.pin.in.out") {
                send(.selectTextClicked)
            },
            MenuItem("Copy Screen", systemImage: "doc.on.doc") { send(.copyScreenClicked) },
            MenuItem("Wrap Lines", systemImage: "text.alignleft", isChecked: state.wraps) {
                send(.wrapToggled)
            },
            MenuItem("Close Terminal", systemImage: "xmark.circle", role: .destructive) {
                send(.closeClicked)
            }
        ]) {
            RoundFace("ellipsis", label: "More", background: button, tint: .white)
        }
    }
}

@Composable
func QuestionCard(_ prompt: Prompt, _ terminal: RexTerminal?, _ send: EventSink<PaneEvent>) {
    let heading = terminal?.status?.waiting == .permission ? "PERMISSION REQUIRED" : "QUESTION"
    PromptCard(
        heading,
        question: prompt.question,
        options: prompt.options.map {
            PromptChoice(
                number: $0.number,
                text: $0.text,
                detail: $0.detail,
                isPointed: $0.isPointed
            )
        },
        context: prompt.context
    ) { number in
        if let option = prompt.options.first(where: { $0.number == number }) {
            send(.optionClicked(option))
        }
    }
}

/// The two trays' switches, the open tray, the row of keys and the reply.
@Composable
private func PaneBottomBar(_ state: PaneState, _ send: EventSink<PaneEvent>) {
    Column(
        Modifier.empty
            .fillMaxWidth()
            .background(TerminalChrome.bar)
            .navigationBarsPadding()
            .padding(top: 6, bottom: 8),
        verticalArrangement: .spacedBy(8)
    ) {
        Row(
            Modifier.empty
                .fillMaxWidth()
                .padding(horizontal: 10),
            horizontalArrangement: .spacedBy(8)
        ) {
            TrayToggle("Keys", systemImage: "keyboard", isOn: state.tray == .keys) {
                send(.trayClicked(.keys))
            }
            TrayToggle("Quick", systemImage: "bolt.fill", isOn: state.tray == .quick) {
                send(.trayClicked(.quick))
            }
        }
        if let upload = state.upload { UploadLine(upload) }
        switch state.tray {
        case .none: KeyRow(state.keys) { send(.keyClicked($0)) }
        case .keys: KeysTray(state.keys) { send(.keyClicked($0)) }
        case .quick:
            QuickTray(state.quickGroups, send)
            KeyRow(state.keys) { send(.keyClicked($0)) }
        }
        Row(
            Modifier.empty
                .fillMaxWidth()
                .padding(start: 10),
            verticalAlignment: .bottom
        ) {
            AttachButton(state.terminal != nil && state.upload == nil, size: 44, send)
            Box(Modifier.empty.weight(1)) {
                ReplyBar(
                    state.draft,
                    isSending: state.isSending,
                    isEnabled: state.canReply,
                    onChange: { send(.draftChanged($0)) },
                    onSend: { send(.sendClicked) }
                )
            }
        }
    }
}

@Composable
func QuickTray(_ groups: [QuickGroup], _ send: EventSink<PaneEvent>) {
    Column(Modifier.empty.fillMaxWidth(), verticalArrangement: .spacedBy(10)) {
        for group in groups {
            key(group.title) {
                QuickReplies(group.title, group.replies) { send(.quickReplyClicked($0)) }
            }
        }
    }
}
