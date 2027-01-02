import CorePresenter
import CoreUI
import Foundation
import SwiftMultiplatform
import SwiftMultiplatformCupertino
import SwiftMultiplatformRuntime
import UIKit

/// iPhone, iPad and Mac: the terminal's text, dark as the terminal, selected as anywhere on the system; on the Mac with the mouse, then Cmd-C.
@Composable
func PaneTextScreen(_ screen: Screen<PaneTextState, PaneTextEvent>) {
    NavigationBarHidden(true)
    let barGround = terminalStatusBar()
    DarkTheme { TextPageHolder(screen, barGround: barGround) }
}

@Composable
private func TextPageHolder(_ screen: Screen<PaneTextState, PaneTextEvent>, barGround: Color?) {
    let state = screen.state, send = screen.eventSink
    let shown = Binding(get: { state.showsLinks }, set: { if !$0 { send(.linksDismissed) } })
    FillHiddenBar {
        Box(Modifier.empty.fillMaxSize()) {
            PageGround(Color(0xFF000000 | terminalScreenBackground))
            if let barGround { AbovePageGround(barGround) }
            TextPage(state, send)
        }
    }
    Sheet(isPresented: shown, detents: [.medium, .large]) { LinkList(state.links, send) }
}

@Composable
private func TextPage(_ state: PaneTextState, _ send: EventSink<PaneTextEvent>) {
    let mode = Binding(
        get: { state.mode == .screen ? 0 : 1 },
        set: { send(.modeClicked($0 == 0 ? .screen : .unwrapped)) }
    )
    Column(Modifier.empty.fillMaxSize()) {
        TextBar(state, send)
        SegmentedControl(
            selection: mode,
            segments: ["Screen", "Unwrapped"],
            modifier: Modifier.empty.padding(horizontal: 12, vertical: 6)
        )
        Box(
            Modifier.empty
                .weight(1)
                .fillMaxWidth()
                .navigationBarsPadding()
        ) {
            if let text = state.text {
                key(state.mode) { SelectableText(text) }
            } else {
                Text(
                    state.problem.isEmpty ? "Reading…" : state.problem,
                    modifier: Modifier.empty
                        .align(.center)
                        .padding(24),
                    size: 15,
                    color: TerminalChrome.secondary
                )
            }
        }
    }
}

@Composable
private func TextBar(_ state: PaneTextState, _ send: EventSink<PaneTextEvent>) {
    let button = Color(0xFF232833)
    let showList = LocalShowList.current
    // While the list is hidden the window's buttons stand over this line.
    Row(
        Modifier.empty
            .fillMaxWidth()
            .statusBarsPadding()
            .padding(start: showList == nil ? 12 : 84, top: 6, end: 12, bottom: 6),
        horizontalArrangement: .spacedBy(10),
        verticalAlignment: .center
    ) {
        RoundButton(
            "chevron.left",
            label: "Back",
            background: button,
            tint: .white,
            size: 36,
            pointSize: 16
        ) { send(.backClicked) }
        Text(
            "Select Text",
            modifier: Modifier.empty.weight(1),
            size: 16,
            fontWeight: .semiBold,
            color: TerminalChrome.text,
            maxLines: 1
        )
        BarButton("Links", ground: button, isEnabled: state.text != nil) { send(.linksClicked) }
        BarButton("Copy All", ground: button, isEnabled: state.text != nil) {
            send(.copyAllClicked)
        }
    }
}

/// A word in a capsule as high as the back button's circle.
@Composable
private func BarButton(
    _ title: String,
    ground: Color,
    isEnabled: Bool,
    onClick: @escaping () -> Void
) {
    Box(
        Modifier.empty
            .height(36)
            .clip(.capsule)
            .background(ground)
            .clickable(enabled: isEnabled, role: .button, onClick)
            .padding(horizontal: 14),
        contentAlignment: .center
    ) {
        Text(
            title,
            size: 15,
            fontWeight: .medium,
            color: isEnabled ? TerminalChrome.text : TerminalChrome.secondary,
            maxLines: 1
        )
    }
}

/// Opens at the end, as the terminal does. The text is as the server gave it, so that what is copied is exact.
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
                        fontDesign: .monospaced,
                        color: Color(0xFF000000 | terminalScreenForeground),
                        lineHeight: .sp(17)
                    )
                }
            }
        }
    }
}

@Composable
private func LinkList(_ links: [String], _ send: EventSink<PaneTextEvent>) {
    Column(
        Modifier.empty
            .fillMaxWidth()
            .verticalScroll(rememberScrollState())
            .padding(horizontal: 20, vertical: 16)
    ) {
        // The Mac's sheet has no swipe and no click beside it that closes it, so it has a button, which Escape presses too.
        Row(
            Modifier.empty
                .fillMaxWidth()
                .padding(bottom: 8),
            verticalAlignment: .center
        ) {
            Text(
                "Links and Paths",
                modifier: Modifier.empty.weight(1),
                size: 17,
                fontWeight: .semiBold
            )
            Box(
                Modifier.empty
                    .keyboardShortcut(UIKeyCommand.inputEscape, modifiers: []) {
                        send(.linksDismissed)
                    }
                    .clickable(role: .button) { send(.linksDismissed) }
                    .padding(horizontal: 8, vertical: 6)
            ) {
                Text("Done", size: 15, fontWeight: .semiBold, color: LocalColorScheme.current.tint)
            }
        }
        if links.isEmpty { Text("There are none in this text.", size: 15) }
        for link in links {
            key(link) {
                Row(
                    Modifier.empty
                        .fillMaxWidth()
                        .clickable { send(.linkClicked(link)) }
                        .padding(vertical: 12),
                    horizontalArrangement: .spacedBy(12),
                    verticalAlignment: .center
                ) {
                    Icon(
                        systemName: "doc.on.doc",
                        contentDescription: "Copy",
                        pointSize: 15,
                        tint: LocalColorScheme.current.tint
                    )
                    Text(
                        link,
                        modifier: Modifier.empty.weight(1),
                        size: 14,
                        fontDesign: .monospaced
                    )
                }
            }
        }
    }
}
