import CorePresenter
import CoreUI
import DataRexApi
import Foundation
import SwiftMultiplatform
import SwiftMultiplatformCupertino
import SwiftMultiplatformRuntime

/// The terminal beside the list (iPad): a title line, the text, and one line below for the trays and the reply. The keys are only
/// there while their tray is open, as there is a keyboard.
@Composable
func PaneDetail(_ state: PaneState, _ send: EventSink<PaneEvent>) {
    // Long lines wrap in the panel: the body never scrolls sideways unless the reader switches Wrap Lines off.
    let wraps = state.wraps
    Column(
        Modifier.empty
            .fillMaxSize()
            .imePadding()
    ) {
        DetailTitle(state, wraps: wraps, send)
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
                    wraps: wraps,
                    modifier: Modifier.empty.fillMaxSize(),
                    textSize: 13,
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
            if let prompt = state.prompt {
                Box(Modifier.empty.widthIn(max: 640)) { QuestionCard(prompt, state.terminal, send) }
            }
        }
        DetailBottomBar(state, send)
    }
}

@Composable
private func DetailTitle(_ state: PaneState, wraps: Bool, _ send: EventSink<PaneEvent>) {
    let showList = LocalShowList.current
    let title = state.terminal.map { textPresentation(terminalTitle($0)) } ?? "Terminal"
    let place = state.terminal.map { terminalPlace($0) } ?? ""
    let task = state.terminal.map { textPresentation(terminalTask($0)) } ?? ""
    let linkProblem = linkText(state.link)
    // A lost link leaves the task out, so that the end of the line is not cut off.
    let about = !task.isEmpty && linkProblem.isEmpty ? task : place == title ? "" : place
    let below = [about, state.sessionLabel, linkProblem]
        .filter { !$0.isEmpty }
        .joined(separator: "  ·  ")
    // While the list is hidden the window's buttons stand over this line.
    Row(
        Modifier.empty
            .fillMaxWidth()
            .background(TerminalChrome.bar)
            .statusBarsPadding()
            .height(56)
            .padding(start: showList == nil ? 16 : 84, top: 8, end: 10, bottom: 2),
        horizontalArrangement: .spacedBy(10),
        verticalAlignment: .center
    ) {
        if let showList {
            RoundButton(
                "sidebar.leading",
                label: "Show Sidebar",
                background: .transparent,
                tint: TerminalChrome.text,
                size: 32,
                pointSize: 14,
                onClick: showList.show
            )
        }
        if let terminal = state.terminal {
            ProgramBadge(terminal, size: 26, ring: TerminalChrome.bar)
        }
        DetailHeading(title, below: below, Modifier.empty.weight(1))
        DetailMenu(wraps: wraps, send)
    }
}

@Composable
private func DetailHeading(_ title: String, below: String, _ modifier: Modifier = .empty) {
    Column(modifier, verticalArrangement: .spacedBy(1)) {
        Text(
            title,
            size: 14,
            fontWeight: .semiBold,
            color: TerminalChrome.text,
            overflow: .ellipsis,
            softWrap: false,
            maxLines: 1
        )
        if !below.isEmpty {
            Text(
                below,
                size: 12,
                color: TerminalChrome.secondary,
                overflow: .ellipsis,
                softWrap: false,
                maxLines: 1
            )
        }
    }
}

@Composable
private func DetailMenu(wraps: Bool, _ send: EventSink<PaneEvent>) {
    Menu(items: [
        MenuItem("Select Text", systemImage: "selection.pin.in.out") { send(.selectTextClicked) },
        MenuItem("Copy Screen", systemImage: "doc.on.doc") { send(.copyScreenClicked) },
        MenuItem("Wrap Lines", systemImage: wraps ? "checkmark" : nil) { send(.wrapToggled) },
        MenuItem("Close Terminal", systemImage: "trash", role: .destructive) {
            send(.closeClicked)
        }
    ]) {
        RoundFace(
            "ellipsis",
            label: "More",
            background: TerminalChrome.key,
            tint: TerminalChrome.text,
            size: 30,
            pointSize: 14
        )
    }
}

/// The open tray, then the trays' switches, the reply field and the send button on one line.
@Composable
private func DetailBottomBar(_ state: PaneState, _ send: EventSink<PaneEvent>) {
    Column(
        Modifier.empty
            .fillMaxWidth()
            .background(TerminalChrome.bar)
            .navigationBarsPadding()
            .padding(vertical: 8),
        verticalArrangement: .spacedBy(8)
    ) {
        switch state.tray {
        case .none: EmptyTray()
        case .keys:
            Box(Modifier.empty.widthIn(max: 560)) { KeysTray(state.keys) { send(.keyClicked($0)) } }
        case .quick: Box(Modifier.empty.widthIn(max: 560)) { QuickTray(state.quickGroups, send) }
        }
        if let upload = state.upload { UploadLine(upload) }
        Row(
            Modifier.empty
                .fillMaxWidth()
                .padding(start: 8),
            verticalAlignment: .bottom
        ) {
            AttachButton(state.terminal != nil && state.upload == nil, size: 36, send)
            Box(Modifier.empty.height(36), contentAlignment: .center) {
                TrayToggle("Keys", systemImage: "keyboard", isOn: state.tray == .keys, padding: 9) {
                    send(.trayClicked(.keys))
                }
            }
            Box(Modifier.empty.height(36), contentAlignment: .center) {
                TrayToggle(
                    "Quick",
                    systemImage: "bolt.fill",
                    isOn: state.tray == .quick,
                    padding: 9
                ) { send(.trayClicked(.quick)) }
            }
            Box(Modifier.empty.weight(1)) {
                ReplyBar(
                    state.draft,
                    isSending: state.isSending,
                    isEnabled: state.canReply,
                    height: 36,
                    onChange: { send(.draftChanged($0)) },
                    onSend: { send(.sendClicked) }
                )
            }
        }
    }
}

@Composable
private func EmptyTray() {}
