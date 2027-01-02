#if targetEnvironment(macCatalyst)
    import CorePresenter
    import CorePrompts
    import CoreUI
    import DataRexApi
    import Foundation
    import SwiftMultiplatform
    import SwiftMultiplatformCupertino
    import SwiftMultiplatformRuntime

    /// The Mac's panel: a low title line, and the terminal filling the rest. There is no reply field: what is typed goes to the terminal while
    /// the panel has the keyboard, which it takes when it opens and at a click.
    @Composable
    func MacPaneDetail(_ state: PaneState, _ send: EventSink<PaneEvent>) {
        let wraps = state.wraps
        let focus = remember { FocusRequester() }
        let clipboard = LocalClipboardManager.current
        let id = state.terminal?.id
        LaunchedEffect(id) { _ in
            try? await Task.sleep(nanoseconds: 100_000_000)
            focus.requestFocus()
        }
        Column(
            Modifier.empty
                .fillMaxSize()
                .background(terminalGround(state.screen))
                .focusRequester(focus)
                .onPreviewKeyEvent { macKeyPressed($0, send, clipboard: clipboard) }
                .focusable()
                .pointerInput(true) { scope in
                    try await scope.detectTapGestures(onPress: { _, _ in
                        await MainActor.run { _ = focus.requestFocus() }
                    })
                }
        ) {
            MacDetailTitle(state, wraps: wraps, send)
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
                        textSize: MacPanel.textSize,
                        lineHeight: MacPanel.lineHeight,
                        insets: EdgeInsets(start: 11, top: 4, end: 8, bottom: 6),
                        family: MacPanel.font,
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
                if let upload = state.upload { UploadLine(upload) }
                if let prompt = state.prompt { MacQuestion(prompt, state.terminal, send) }
            }
            MacTray(state, send)
        }
    }

    @Composable
    private func MacDetailTitle(_ state: PaneState, wraps: Bool, _ send: EventSink<PaneEvent>) {
        let showList = LocalShowList.current
        let title = state.terminal.map { textPresentation(terminalTitle($0)) } ?? "Terminal"
        let place = state.terminal.map { terminalPlace($0) } ?? ""
        let task = state.terminal.map { textPresentation(terminalTask($0)) } ?? ""
        let linkProblem = linkText(state.link)
        // A lost link leaves the task out, so that the end of the line is not cut off.
        let about = !task.isEmpty && linkProblem.isEmpty ? task : place == title ? "" : place
        let beside = [about, state.sessionLabel, linkProblem]
            .filter { !$0.isEmpty }
            .joined(separator: "  ·  ")
        // While the list is hidden the window's buttons stand over this line.
        Row(
            Modifier.empty
                .fillMaxWidth()
                .height(MacPanel.strip)
                .padding(start: showList == nil ? 11 : 80, end: 8),
            horizontalArrangement: .spacedBy(7.5),
            verticalAlignment: .center
        ) {
            if let showList {
                MacIconButton(
                    "sidebar.leading",
                    label: "Show Sidebar",
                    tint: MacPanel.secondary,
                    size: 28,
                    pointSize: 15,
                    onClick: showList.show
                )
            }
            if let terminal = state.terminal { MacTitleGlyph(terminal) }
            MacTitleText(title, beside: beside, Modifier.empty.weight(1))
            AttachButton(
                state.terminal != nil && state.upload == nil,
                size: 24,
                send,
                background: .transparent,
                pointSize: 14
            )
            MacTextButton("Keys", isOn: state.tray == .keys) { send(.trayClicked(.keys)) }
            MacTextButton("Quick", isOn: state.tray == .quick) { send(.trayClicked(.quick)) }
            MacPaneMenu(wraps: wraps, send)
        }
    }

    /// The title, and beside it what says more; the whole of both on hovering.
    @Composable
    private func MacTitleText(_ title: String, beside: String, _ modifier: Modifier = .empty) {
        Row(
            modifier.help(beside.isEmpty ? title : title + "\n" + beside),
            horizontalArrangement: .spacedBy(10),
            verticalAlignment: .center
        ) {
            Text(
                title,
                modifier: Modifier.empty.weight(1, fill: false),
                size: 13,
                fontWeight: .medium,
                color: MacPanel.text,
                overflow: .ellipsis,
                softWrap: false,
                maxLines: 1
            )
            if !beside.isEmpty {
                Text(
                    beside,
                    size: 12,
                    color: MacPanel.dim,
                    overflow: .ellipsis,
                    softWrap: false,
                    maxLines: 1
                )
            }
        }
    }

    @Composable
    private func MacPaneMenu(wraps: Bool, _ send: EventSink<PaneEvent>) {
        Menu(items: [
            MenuItem("Select Text", systemImage: "selection.pin.in.out") {
                send(.selectTextClicked)
            },
            MenuItem("Copy Screen", systemImage: "doc.on.doc") { send(.copyScreenClicked) },
            MenuItem("Wrap Lines", systemImage: wraps ? "checkmark" : nil) { send(.wrapToggled) },
            MenuItem("Close Terminal", systemImage: "trash", role: .destructive) {
                send(.closeClicked)
            }
        ]) {
            Box(
                Modifier.empty
                    .width(26)
                    .height(22),
                contentAlignment: .center
            ) {
                Icon(
                    systemName: "ellipsis",
                    contentDescription: "More",
                    pointSize: 15,
                    tint: MacPanel.secondary
                )
            }
        }
    }

    /// Claude's sign stands bare, as in Rex; other programs keep a small tile.
    @Composable
    private func MacTitleGlyph(_ terminal: RexTerminal) {
        let look = programLook(terminal)
        if look.glyph == ">_" {
            MacBadge(terminal)
        } else {
            Text(
                textPresentation(look.glyph),
                size: 15,
                fontWeight: .bold,
                color: MacPanel.text,
                softWrap: false,
                maxLines: 1
            )
        }
    }

    @Composable
    private func MacQuestion(
        _ prompt: Prompt,
        _ terminal: RexTerminal?,
        _ send: EventSink<PaneEvent>
    ) {
        let heading = terminal?.status?.waiting == .permission ? "PERMISSION REQUIRED" : "QUESTION"
        MacPromptCard(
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

    @Composable
    private func MacTray(_ state: PaneState, _ send: EventSink<PaneEvent>) {
        switch state.tray {
        case .none: MacNoTray()
        case .keys: MacKeysTray(state.keys) { send(.keyClicked($0)) }
        case .quick:
            MacQuickTray(state.quickGroups.map { (title: $0.title, replies: $0.replies) }) {
                send(.quickReplyClicked($0))
            }
        }
    }

    @Composable
    private func MacNoTray() {}
#endif
