import CorePresenter
import CoreUI
import SwiftMultiplatform
import SwiftMultiplatformMaterial3
import SwiftMultiplatformRuntime

private let ground = Color(0xFF000000 | materialTerminalBackground)

/// Android and Linux: the terminal's text, dark as the terminal, selected with the system's handles and copied with its menu.
@Composable
func PaneTextScreen(_ screen: Screen<PaneTextState, PaneTextEvent>) {
    DarkPageBars()
    MaterialTheme(colorScheme: darkColors) { TextContent(screen) }
}

@Composable
private func TextContent(_ screen: Screen<PaneTextState, PaneTextEvent>) {
    let state = screen.state, send = screen.eventSink
    Surface(Modifier.empty.fillMaxSize(), color: ground, contentColor: Color(0xFFE6E6E6)) {
        Column(Modifier.empty.fillMaxSize()) {
            TextBar(state, send)
            ModeRow(state.mode, send)
            Box(
                Modifier.empty
                    .weight(1)
                    .fillMaxWidth()
                    .navigationBarsPadding()
            ) {
                if let text = state.text {
                    key(state.mode) { SelectableText(text) }
                } else if state.problem.isEmpty {
                    CircularProgressIndicator(modifier: Modifier.empty.align(.center))
                } else {
                    Text(
                        state.problem,
                        modifier: Modifier.empty
                            .align(.center)
                            .padding(24),
                        size: 16
                    )
                }
                if state.showsLinks {
                    LinksPanel(state.links, send, Modifier.empty.align(.bottomCenter))
                }
            }
        }
    }
    BackHandler(enabled: state.showsLinks) { send(.linksDismissed) }
}

@Composable
private func TextBar(_ state: PaneTextState, _ send: EventSink<PaneTextEvent>) {
    TopAppBar(
        title: { Text("Select Text", size: 18, maxLines: 1) },
        navigationIcon: {
            IconButton(onClick: { send(.backClicked) }) {
                Icon(imageVector: arrowBackIcon, contentDescription: "Back")
            }
        },
        actions: {
            TextButton(onClick: { send(.linksClicked) }, enabled: state.text != nil) {
                Text("Links", size: 15)
            }
            TextButton(onClick: { send(.copyAllClicked) }, enabled: state.text != nil) {
                Text("Copy All", size: 15)
            }
        },
        colors: TopAppBarDefaults.topAppBarColors(
            containerColor: ground,
            scrolledContainerColor: ground
        )
    )
}

@Composable
private func ModeRow(_ mode: TextMode, _ send: EventSink<PaneTextEvent>) {
    SingleChoiceSegmentedButtonRow(
        Modifier.empty
            .fillMaxWidth()
            .padding(start: 12, end: 12, bottom: 8)
    ) { row in
        row.SegmentedButton(
            selected: mode == .screen,
            onClick: { send(.modeClicked(.screen)) },
            shape: SegmentedButtonDefaults.itemShape(index: 0, count: 2)
        ) {
            Text("Screen", size: 14)
        }
        row.SegmentedButton(
            selected: mode == .unwrapped,
            onClick: { send(.modeClicked(.unwrapped)) },
            shape: SegmentedButtonDefaults.itemShape(index: 1, count: 2)
        ) {
            Text("Unwrapped", size: 14)
        }
    }
}

/// Opens at the end, as the terminal does. The text is the server's own, so that a selection copies what the program wrote; the signs
/// JetBrains Mono lacks are in the app's copy of the font.
@Composable
private func SelectableText(_ text: String) {
    let down = rememberScrollState()
    let isPlaced = remember { mutableStateOf(false) }
    let blocks = remember(text) { textBlocks(text) }
    LaunchedEffect(down.maxValue) { _ in
        if !isPlaced.value, down.maxValue > 0 {
            down.scrollTo(down.maxValue)
            isPlaced.value = true
        }
    }
    SelectionContainer(Modifier.empty.fillMaxSize()) {
        Column(
            Modifier.empty
                .fillMaxSize()
                .verticalScroll(down)
                .padding(horizontal: 12, vertical: 8)
        ) {
            for (number, block) in blocks.enumerated() {
                key(number) {
                    Text(
                        block,
                        modifier: Modifier.empty.fillMaxWidth(),
                        size: 13,
                        color: Color(0xFF000000 | materialTerminalText),
                        fontFamily: terminalFont,
                        lineHeight: .sp(17)
                    )
                }
            }
        }
    }
}

/// Over the lower part of the text. A panel in the page rather than a sheet in a window of its own, which crashes the app as it opens.
@Composable
private func LinksPanel(_ links: [String], _ send: EventSink<PaneTextEvent>, _ modifier: Modifier) {
    Surface(
        modifier
            .fillMaxWidth()
            .heightIn(max: 420),
        shape: .rounded(16),
        color: Color(0xFF1A1D23),
        contentColor: Color(0xFFE6E6E6)
    ) {
        Column(
            Modifier.empty
                .fillMaxWidth()
                .verticalScroll(rememberScrollState())
                .padding(bottom: 12)
        ) {
            Row(
                Modifier.empty
                    .fillMaxWidth()
                    .padding(start: 20, top: 4, end: 8),
                verticalAlignment: .center
            ) {
                Text(
                    "Links and Paths",
                    modifier: Modifier.empty.weight(1),
                    size: 18,
                    fontWeight: .semibold
                )
                IconButton(onClick: { send(.linksDismissed) }) {
                    Icon(imageVector: closeIcon, contentDescription: "Close")
                }
            }
            if links.isEmpty {
                Text(
                    "There are none in this text.",
                    modifier: Modifier.empty.padding(horizontal: 20, vertical: 8),
                    size: 15
                )
            }
            for link in links {
                key(link) {
                    Row(
                        Modifier.empty
                            .fillMaxWidth()
                            .clickable { send(.linkClicked(link)) }
                            .heightIn(min: 48)
                            .padding(horizontal: 20, vertical: 10),
                        horizontalArrangement: .spacedBy(14),
                        verticalAlignment: .center
                    ) {
                        Icon(
                            imageVector: copyIcon,
                            contentDescription: "Copy",
                            modifier: Modifier.empty.size(20)
                        )
                        Text(
                            link,
                            modifier: Modifier.empty.weight(1),
                            size: 14,
                            fontFamily: terminalFont,
                            lineHeight: .sp(19)
                        )
                    }
                }
            }
        }
    }
}
