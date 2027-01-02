import CorePresenter
import CorePrompts
import CoreUI
import DataRexApi
import SwiftMultiplatform
import SwiftMultiplatformMaterial3
import SwiftMultiplatformPlatformBridge
import SwiftMultiplatformRuntime

private let paneColor = Color(0xFF000000 | materialTerminalBackground)
private let barColor = Color(0xFF1A1D23)

/// Android and Linux: Material 3, always dark. The terminal is the screen: a slim bar above it, and below it a question's answers as buttons, a row of
/// the keys a phone lacks, and a field for the reply, which rise with the keyboard.
@Composable
func PaneScreen(_ screen: Screen<PaneState, PaneEvent>) {
    DarkPageBars()
    MaterialTheme(colorScheme: darkColors) {
        PaneContent(screen)
        if let terminal = screen.state.closingTerminal {
            CloseTerminalDialog(
                terminal,
                onClose: { screen.eventSink(.closeConfirmed) },
                onCancel: { screen.eventSink(.closeDismissed) }
            )
        }
    }
}

@Composable
private func PaneContent(_ screen: Screen<PaneState, PaneEvent>) {
    let state = screen.state, send = screen.eventSink
    // On a phone the scroll control would lie over the text, so there it stands in the row of the toggles.
    let isNarrow = LocalConfiguration.current.screenWidthDp < 600
    // The bar, the toggles and the reply get the state without the terminal's text and what is typed, so that a read of the screen does not
    // run them again, nor a typed letter any but the reply.
    var chrome = state
    (chrome.screen, chrome.rows, chrome.header, chrome.draft) = (.empty, .empty, .empty, "")
    (chrome.rowBase, chrome.command) = (0, nil)
    var reply = chrome
    reply.draft = state.draft
    Surface(Modifier.empty.fillMaxSize(), color: paneColor, contentColor: Color(0xFFE6E6E6)) {
        Column(Modifier.empty.fillMaxSize()) {
            PaneBar(chrome, send)
            if LocalInColumns.current { HorizontalDivider(color: Color(0xFF3A3F4B)) }
            // The terminal and the question share what the bar and the keyboard leave, the question at most most of it.
            BoxWithConstraints(
                Modifier.empty
                    .weight(1)
                    .fillMaxWidth()
            ) { space in
                Column(Modifier.empty.fillMaxSize()) {
                    Box(
                        Modifier.empty
                            .weight(1)
                            .fillMaxWidth()
                    ) {
                        TerminalView(
                            terminalHistory(state),
                            wraps: state.wraps,
                            Modifier.empty.fillMaxSize(),
                            onTopReached: { send(.topReached) },
                            onEndReached: { send(.endReached) },
                            onFollowingChanged: { send(.followingChanged($0)) },
                            hasEndButton: !state.scrollsHistory,
                            onLongPress: { send(.selectTextClicked) }
                        )
                        // A terminal that was read and has no text says so, so that it does not look broken.
                        if state.isBlank {
                            Text(
                                "Nothing here yet",
                                modifier: Modifier.empty.align(.center),
                                size: 15,
                                color: Color(0xFFA9AFBC)
                            )
                        }
                        if state.scrollsHistory && !isNarrow {
                            ScrollControl(state, send, Modifier.empty.align(.bottomEnd))
                        }
                    }
                    if let prompt = state.prompt {
                        PromptCard(
                            prompt,
                            isPermission: state.terminal?.status?.waiting == .permission,
                            maxHeight: min(330, space.maxH * 0.7),
                            send
                        )
                    }
                }
            }
            Column(
                Modifier.empty
                    .fillMaxWidth()
                    .background(barColor)
                    .navigationBarsPadding()
                    .imePadding()
            ) {
                if let upload = state.upload { UploadLine(upload) }
                TrayToggles(chrome, showsScroll: isNarrow && state.scrollsHistory, send)
                switch state.tray {
                case .keys: KeyGrid(state.keys, send)
                case .quick: QuickTray(state.quickGroups, send)
                case .none: KeyRow(state.keys, send)
                }
                ReplyRow(reply, send)
            }
        }
    }
}

@Composable
private func PaneBar(_ state: PaneState, _ send: EventSink<PaneEvent>) {
    let open = remember { mutableStateOf(false) }
    let terminal = state.terminal
    let inColumns = LocalInColumns.current
    TopAppBar(
        title: {
            Row(horizontalArrangement: .spacedBy(8), verticalAlignment: .center) {
                if let terminal { ProgramBadge(terminal, size: 28, behind: paneColor) }
                Column {
                    let title = terminal.map(terminalTitle) ?? "Terminal",
                        task = terminal.map(terminalTask) ?? ""
                    let place = task.isEmpty ? terminal.map(terminalPlace) ?? "" : ""
                    Text(
                        barTitle(title, place),
                        size: 16,
                        lineHeight: .sp(21),
                        overflow: .ellipsis,
                        maxLines: 1
                    )
                    // A lost link is said here too: the terminal stands still until it is back.
                    let problem = linkText(state.link)
                    let below = [
                        problem.isEmpty ? materialPlainSymbols(task) : "", state.sessionLabel,
                        problem
                    ]
                    .filter { !$0.isEmpty }
                    .joined(separator: "  ·  ")
                    if !below.isEmpty {
                        Text(
                            below,
                            size: 13,
                            color: Color(0xFFA9AFBC),
                            lineHeight: .sp(17),
                            overflow: .ellipsis,
                            maxLines: 1
                        )
                    }
                }
            }
        },
        navigationIcon: {
            // Beside the list there is nothing to go back to see.
            if !inColumns {
                IconButton(onClick: { send(.backClicked) }) {
                    Icon(imageVector: arrowBackIcon, contentDescription: "Back")
                }
            }
        },
        actions: {
            Box {
                IconButton(onClick: { open.value = true }) {
                    Icon(imageVector: moreIcon, contentDescription: "More")
                }
                DropdownMenu(expanded: open.value, onDismissRequest: { open.value = false }) {
                    DropdownMenuItem(
                        text: { Text("Select Text", size: 16) },
                        onClick: {
                            open.value = false; send(.selectTextClicked)
                        },
                        leadingIcon: { Icon(imageVector: selectIcon, contentDescription: nil) }
                    )
                    DropdownMenuItem(
                        text: { Text("Copy Screen", size: 16) },
                        onClick: {
                            open.value = false; send(.copyScreenClicked)
                        },
                        leadingIcon: { Icon(imageVector: copyIcon, contentDescription: nil) }
                    )
                    DropdownMenuItem(
                        text: { Text("Wrap Lines", size: 16) },
                        onClick: {
                            open.value = false; send(.wrapToggled)
                        },
                        leadingIcon: { Icon(imageVector: wrapIcon, contentDescription: nil) },
                        trailingIcon: state.wraps
                            ? { Icon(imageVector: checkIcon, contentDescription: "On") } : nil
                    )
                    DropdownMenuItem(
                        text: {
                            Text(
                                "Close Terminal",
                                size: 16,
                                color: MaterialThemeValues.colorScheme.error
                            )
                        },
                        onClick: {
                            open.value = false; send(.closeClicked)
                        },
                        leadingIcon: {
                            Icon(
                                imageVector: closeIcon,
                                contentDescription: nil,
                                tint: MaterialThemeValues.colorScheme.error
                            )
                        }
                    )
                }
            }
        },
        colors: TopAppBarDefaults.topAppBarColors(
            containerColor: paneColor,
            scrolledContainerColor: paneColor
        )
    )
}

private func barTitle(_ title: String, _ place: String) -> AnnotatedString {
    let builder = AnnotatedString.Builder()
    builder.withStyle(SpanStyle(fontWeight: .semibold)) { $0.append(materialPlainSymbols(title)) }
    if !place.isEmpty {
        builder.withStyle(SpanStyle(color: Color(0xFFA9AFBC), fontSize: .sp(13))) {
            $0.append("  " + place)
        }
    }
    return builder.toAnnotatedString()
}

/// For a program that scrolls its own history: a screenful up and down, and while it is back from the end, how far and the way there.
/// The two arrows stay where they are; the rest comes above them.
@Composable
private func ScrollControl(_ state: PaneState, _ send: EventSink<PaneEvent>, _ modifier: Modifier) {
    Column(
        modifier.padding(end: 8, bottom: 8),
        verticalArrangement: .spacedBy(8),
        horizontalAlignment: .end
    ) {
        if state.linesBack > 0 {
            Surface(shape: .rounded(8), color: Color(0xE62B2F38), contentColor: Color(0xFFF0F1F5)) {
                Text(
                    "\(state.linesBack) lines back",
                    modifier: Modifier.empty.padding(horizontal: 8, vertical: 4),
                    size: 13
                )
            }
        }
        ScrollButton(
            latestIcon,
            "Latest",
            isEnabled: !state.isJumpingToLatest,
            isBusy: state.isJumpingToLatest
        ) { send(.latestClicked) }
        ScrollButton(upIcon, "Earlier", isEnabled: true, isBusy: state.isLoadingEarlier) {
            send(.olderClicked)
        }
        ScrollButton(downIcon, "Later", isEnabled: true, isBusy: false) { send(.newerClicked) }
    }
}

/// The scroll control in one line, the arrows at the end where they stay; how far back and the way to the end come before them.
@Composable
private func ScrollRow(_ state: PaneState, _ send: EventSink<PaneEvent>, _ modifier: Modifier) {
    Row(
        modifier.padding(vertical: 2),
        horizontalArrangement: .spacedBy(6, alignment: .end),
        verticalAlignment: .center
    ) {
        if state.linesBack > 0 {
            Text(
                "\(state.linesBack)\nback",
                modifier: Modifier.empty.weight(1),
                size: 12,
                color: Color(0xFFA9AFBC),
                textAlign: .end,
                lineHeight: .sp(15),
                maxLines: 2
            )
        }
        ScrollButton(
            latestIcon,
            "Latest",
            isEnabled: !state.isJumpingToLatest,
            isBusy: state.isJumpingToLatest,
            size: 44
        ) { send(.latestClicked) }
        ScrollButton(upIcon, "Earlier", isEnabled: true, isBusy: state.isLoadingEarlier, size: 44) {
            send(.olderClicked)
        }
        ScrollButton(downIcon, "Later", isEnabled: true, isBusy: false, size: 44) {
            send(.newerClicked)
        }
    }
}

/// Round, and see-through enough to read what is under it. A spinner takes the arrow's place while its scroll is on the way.
@Composable
private func ScrollButton(
    _ image: ImageVector,
    _ label: String,
    isEnabled: Bool,
    isBusy: Bool,
    size: CGFloat = 48,
    onClick: @escaping () -> Void
) {
    Surface(
        onClick: onClick,
        modifier: Modifier.empty.size(size),
        enabled: isEnabled,
        shape: .circle,
        color: isEnabled || isBusy ? Color(0xB83A4050) : Color(0x702B2F38),
        contentColor: isEnabled || isBusy ? Color(0xFFF0F1F5) : Color(0x60F0F1F5)
    ) {
        Box(Modifier.empty.fillMaxSize(), contentAlignment: .center) {
            if isBusy {
                CircularProgressIndicator(
                    modifier: Modifier.empty.size(22),
                    color: Color(0xFFF0F1F5)
                )
            } else {
                Icon(imageVector: image, contentDescription: label)
            }
        }
    }
}

/// The program's question, one full-width row for each answer.
@Composable
private func PromptCard(
    _ prompt: Prompt,
    isPermission: Bool,
    maxHeight: CGFloat,
    _ send: EventSink<PaneEvent>
) {
    let colors = MaterialThemeValues.colorScheme
    Surface(
        Modifier.empty
            .fillMaxWidth()
            .padding(start: 8, end: 8, bottom: 8)
            .heightIn(max: maxHeight),
        shape: .rounded(16),
        color: barColor
    ) {
        Column(
            Modifier.empty
                .fillMaxWidth()
                .verticalScroll(rememberScrollState())
                .padding(12),
            verticalArrangement: .spacedBy(8)
        ) {
            Text(
                isPermission ? "PERMISSION REQUIRED" : "QUESTION",
                size: 13,
                fontWeight: .semibold,
                color: Color(0xFFFFB454),
                letterSpacing: .sp(1)
            )
            if !prompt.context.isEmpty {
                Text(
                    materialPlainSymbols(prompt.context.joined(separator: "\n")),
                    size: 13,
                    color: Color(0xFFC4C6D0),
                    fontFamily: terminalFont,
                    lineHeight: .sp(18)
                )
            }
            if !prompt.question.isEmpty {
                Text(materialPlainSymbols(prompt.question), size: 16, lineHeight: .sp(22))
            }
            for option in prompt.options {
                key(option.number) {
                    Surface(
                        onClick: { send(.optionClicked(option)) },
                        modifier: Modifier.empty.fillMaxWidth(),
                        shape: .rounded(12),
                        color: Color(0xFF262A33),
                        border: BorderStroke(
                            option.isPointed ? 2 : 1,
                            option.isPointed ? colors.primary : Color(0xFF3A3F4B)
                        )
                    ) {
                        Row(
                            Modifier.empty
                                .fillMaxWidth()
                                .heightIn(min: 50)
                                .padding(horizontal: 12, vertical: 8),
                            horizontalArrangement: .spacedBy(12),
                            verticalAlignment: .center
                        ) {
                            Box(
                                Modifier.empty
                                    .size(28)
                                    .background(paneColor, shape: .rounded(6)),
                                contentAlignment: .center
                            ) {
                                Text("\(option.number)", size: 15, fontFamily: terminalFont)
                            }
                            Column(Modifier.empty.weight(1), verticalArrangement: .spacedBy(2)) {
                                Text(
                                    materialPlainSymbols(option.text),
                                    size: 16,
                                    lineHeight: .sp(21)
                                )
                                if !option.detail.isEmpty {
                                    Text(
                                        materialPlainSymbols(option.detail),
                                        size: 13,
                                        color: Color(0xFFC4C6D0),
                                        lineHeight: .sp(18)
                                    )
                                }
                            }
                        }
                    }
                }
            }
        }
    }
}

/// The two toggles: all keys, and ready-made replies. On a phone the scroll control of a program's history is at the row's end.
@Composable
private func TrayToggles(_ state: PaneState, showsScroll: Bool, _ send: EventSink<PaneEvent>) {
    let tray = state.tray
    Row(
        Modifier.empty
            .fillMaxWidth()
            .padding(horizontal: 8),
        horizontalArrangement: .spacedBy(8),
        verticalAlignment: .center
    ) {
        TrayToggle("Keys", keyboardIcon, isOpen: tray == .keys) { send(.trayClicked(.keys)) }
        TrayToggle("Quick", boltIcon, isOpen: tray == .quick) { send(.trayClicked(.quick)) }
        if showsScroll { ScrollRow(state, send, Modifier.empty.weight(1)) }
    }
}

@Composable
private func TrayToggle(
    _ text: String,
    _ image: ImageVector,
    isOpen: Bool,
    onClick: @escaping () -> Void
) {
    let color = isOpen ? Color(0xFFD6E3FF) : Color(0xFFC4C6D0)
    Surface(
        onClick: onClick,
        shape: .rounded(percent: 50),
        color: isOpen ? Color(0xFF254776) : Color.clear,
        contentColor: color
    ) {
        Row(
            Modifier.empty
                .heightIn(min: 44)
                .padding(horizontal: 14),
            horizontalArrangement: .spacedBy(8),
            verticalAlignment: .center
        ) {
            Icon(imageVector: image, contentDescription: nil, modifier: Modifier.empty.size(20))
            Text(text, size: 15, fontWeight: .medium)
        }
    }
}

@Composable
private func KeyCap(_ key: TerminalKey, _ modifier: Modifier, _ send: EventSink<PaneEvent>) {
    let label = materialKeyLabel(key)
    Surface(
        onClick: { send(.keyClicked(key)) },
        modifier: modifier,
        shape: .rounded(10),
        color: Color(0xFF2B2F38),
        contentColor: Color(0xFFF0F1F5)
    ) {
        Box(
            Modifier.empty
                .heightIn(min: 46)
                .padding(horizontal: 8),
            contentAlignment: .center
        ) {
            Text(
                label,
                size: label.count == 1 ? 20 : 15,
                fontWeight: .medium,
                fontFamily: terminalFont,
                softWrap: false,
                maxLines: 1
            )
        }
    }
}

/// Always there above the field: one row that scrolls sideways.
@Composable
private func KeyRow(_ keys: [TerminalKey], _ send: EventSink<PaneEvent>) {
    Row(
        Modifier.empty
            .fillMaxWidth()
            .horizontalScroll(rememberScrollState())
            .padding(horizontal: 8, vertical: 4),
        horizontalArrangement: .spacedBy(6)
    ) {
        for terminalKey in materialKeyRow(keys) {
            key(terminalKey) { KeyCap(terminalKey, Modifier.empty.widthIn(min: 52), send) }
        }
    }
}

/// Every key, the arrows together.
@Composable
private func KeyGrid(_ keys: [TerminalKey], _ send: EventSink<PaneEvent>) {
    Column(
        Modifier.empty
            .fillMaxWidth()
            .padding(horizontal: 8, vertical: 4),
        verticalArrangement: .spacedBy(6)
    ) {
        for (number, row) in materialKeyGrid(keys).enumerated() {
            key(number) {
                Row(Modifier.empty.fillMaxWidth(), horizontalArrangement: .spacedBy(6)) {
                    for (column, terminalKey) in row.enumerated() {
                        key(column) {
                            if let terminalKey {
                                KeyCap(terminalKey, Modifier.empty.weight(1), send)
                            } else {
                                Spacer(Modifier.empty.weight(1))
                            }
                        }
                    }
                }
            }
        }
    }
}

@Composable
private func QuickTray(_ groups: [QuickGroup], _ send: EventSink<PaneEvent>) {
    Column(
        Modifier.empty
            .fillMaxWidth()
            .heightIn(max: 260)
            .verticalScroll(rememberScrollState())
            .padding(horizontal: 12, vertical: 4),
        verticalArrangement: .spacedBy(6)
    ) {
        for group in groups {
            key(group.title) {
                Text(
                    group.title.uppercased(),
                    modifier: Modifier.empty.padding(top: 4),
                    size: 13,
                    fontWeight: .semibold,
                    color: Color(0xFFA9AFBC),
                    letterSpacing: .sp(1)
                )
                for start in stride(from: 0, to: group.replies.count, by: 2) {
                    key(start) {
                        Row(Modifier.empty.fillMaxWidth(), horizontalArrangement: .spacedBy(8)) {
                            QuickButton(group.replies[start], Modifier.empty.weight(1), send)
                            if start + 1 < group.replies.count {
                                QuickButton(
                                    group.replies[start + 1],
                                    Modifier.empty.weight(1),
                                    send
                                )
                            } else {
                                Spacer(Modifier.empty.weight(1))
                            }
                        }
                    }
                }
            }
        }
    }
}

@Composable
private func QuickButton(_ reply: String, _ modifier: Modifier, _ send: EventSink<PaneEvent>) {
    OutlinedButton(
        onClick: { send(.quickReplyClicked(reply)) },
        modifier: modifier.heightIn(min: 48),
        shape: .rounded(12)
    ) {
        Text(reply, size: 15, color: Color(0xFFE6E6E6), textAlign: .center, maxLines: 2)
    }
}

@Composable
private func ReplyRow(_ state: PaneState, _ send: EventSink<PaneEvent>) {
    let field = Color(0xFF262A33)
    let draft = rememberTyped(state.draft) { send(.draftChanged($0)) }
    Row(
        Modifier.empty
            .fillMaxWidth()
            .padding(start: 8, top: 4, end: 8, bottom: 8),
        horizontalArrangement: .spacedBy(8),
        verticalAlignment: .bottom
    ) {
        AttachButton(state.terminal != nil && state.upload == nil, send)
        TextField(
            value: draft.text,
            onValueChange: { draft.type($0) },
            modifier: Modifier.empty.weight(1),
            placeholder: { Text("Type a reply…") },
            keyboardOptions: KeyboardOptions(capitalization: .none),
            maxLines: 5,
            shape: .rounded(16),
            colors: TextFieldDefaults.colors(
                focusedContainerColor: field,
                unfocusedContainerColor: field,
                focusedIndicatorColor: .clear,
                unfocusedIndicatorColor: .clear,
                focusedPlaceholderColor: Color(0xFFA9AFBC),
                unfocusedPlaceholderColor: Color(0xFFA9AFBC)
            )
        )
        FilledIconButton(
            onClick: { send(.sendClicked) },
            modifier: Modifier.empty.size(56),
            enabled: state.canReply && !state.isSending,
            shape: .circle,
            colors: IconButtonDefaults.filledIconButtonColors(
                containerColor: Color(0xFFE6E6E6),
                contentColor: Color(0xFF14161A),
                disabledContainerColor: Color(0xFF3A3F4B),
                disabledContentColor: Color(0xFF9097A6)
            )
        ) {
            if state.isSending {
                CircularProgressIndicator(
                    modifier: Modifier.empty.size(22),
                    color: Color(0xFFE6E6E6)
                )
            } else {
                Icon(imageVector: sendIcon, contentDescription: "Send")
            }
        }
    }
}

/// The paperclip: a photo through the camera app, pictures through the system's photo picker, other files through its document picker. None needs a permission.
@Composable
private func AttachButton(_ isEnabled: Bool, _ send: EventSink<PaneEvent>) {
    let open = remember { mutableStateOf(false) }
    // Made here and not in the menu: the result comes when the menu is long gone.
    let photos = rememberPlatformLauncher(
        ActivityResultContracts.PickMultipleVisualMedia(maxItems: 10),
        onError: { send(.pickFailed($0.message)) }
    ) { sendPicked($0, to: send) }
    let files = rememberPlatformLauncher(
        OpenMultipleDocuments(),
        onError: { send(.pickFailed($0.message)) }
    ) { sendPicked($0, to: send) }
    // Where the camera writes. It is saved, so that the picture is still found when Android ended the app behind the camera.
    let place = rememberSaveable { mutableStateOf("") }
    let camera = rememberPlatformLauncher(
        ActivityResultContracts.TakePicture(),
        onError: { send(.pickFailed(cameraFailure($0))) }
    ) { if $0 { sendPicked([place.value], to: send) } }
    // Linux has no camera of this kind.
    let takesPhotos = remember { mutableStateOf(false) }
    LaunchedEffect(true) { _ in
        takesPhotos.value = await PlatformBridge.shared.isAvailable("camera.takePicture")
    }
    Box {
        IconButton(
            onClick: { open.value = true },
            modifier: Modifier.empty
                .width(40)
                .height(56),
            enabled: isEnabled
        ) {
            Icon(imageVector: attachIcon, contentDescription: "Attach")
        }
        DropdownMenu(expanded: open.value, onDismissRequest: { open.value = false }) {
            if takesPhotos.value {
                DropdownMenuItem(
                    text: { Text("Take Photo", size: 16) },
                    onClick: {
                        open.value = false; takePhoto(with: camera, into: place, send)
                    },
                    leadingIcon: { Icon(imageVector: cameraIcon, contentDescription: nil) }
                )
            }
            DropdownMenuItem(
                text: { Text("Photos", size: 16) },
                onClick: {
                    open.value = false; photos.launch(.imageOnly)
                },
                leadingIcon: { Icon(imageVector: photoIcon, contentDescription: nil) }
            )
            DropdownMenuItem(
                text: { Text("Files", size: 16) },
                onClick: {
                    open.value = false; files.launch(["*/*"])
                },
                leadingIcon: { Icon(imageVector: fileIcon, contentDescription: nil) }
            )
        }
    }
}

/// The files on their way, just above the keys.
@Composable
private func UploadLine(_ upload: UploadProgress) {
    Column(
        Modifier.empty
            .fillMaxWidth()
            .padding(start: 16, top: 8, end: 16, bottom: 4),
        verticalArrangement: .spacedBy(6)
    ) {
        Text(upload.label, size: 15, color: Color(0xFFE6E6E6), overflow: .ellipsis, maxLines: 1)
        LinearProgressIndicator(
            progress: { Float(upload.fraction) },
            modifier: Modifier.empty.fillMaxWidth()
        )
    }
}
