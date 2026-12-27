import DataRexApi
import SwiftMultiplatform
import SwiftMultiplatformRuntime

/// JetBrains Mono, from the app's assets (OFL): Android's own monospaced font has no lines or boxes, and what stands in for them is wider
/// than a letter, so rules wrap and boxes don't close.
public let terminalFont = FontFamily(Font("JetBrainsMono-Regular"), Font("JetBrainsMono-Bold", weight: .bold), Font("JetBrainsMono-Italic", style: .italic))

/// The end of a terminal's screen as styled monospaced text on the terminal's dark. It stays at the end unless the reader has scrolled up,
/// and then a button leads back. Wrapping, lines that only pad or rule the server's wider terminal are fitted to the phone first.
@Composable
public func TerminalView(_ screen: TerminalScreen, wraps: Bool, _ modifier: Modifier, onHistoryScroll: ((Int) -> Void)? = nil,
                         onLongPress: (() -> Void)? = nil) {
    let down = rememberScrollState(), sideways = rememberScrollState()
    let follows = remember { mutableStateOf(true) }
    let width = remember { mutableStateOf(CGFloat(0)) }
    let fontScale = LocalDensity.current.fontScale
    let size: CGFloat = wraps ? 13 : 12
    let pull = remember { HistoryPull() }
    pull.notches.lineHeight = size * 1.32 * fontScale
    pull.send = onHistoryScroll
    // The font is 0.6 of its size wide.
    let columns = wraps ? Int((width.value - 24) / (size * fontScale * 0.6)) : 0
    let text = remember(screen, columns) { terminalString(columns > 0 ? materialFit(screen.last(400), columns: columns) : screen.last(400)) }
    // Text that came, or a smaller room as when the keyboard opens, moves the end away: go after it.
    LaunchedEffect(down.maxValue) { _ in
        if follows.value { down.scrollTo(down.maxValue) }
    }
    LaunchedEffect(down.value) { _ in follows.value = down.maxValue - down.value < 48 }
    Box(modifier.combinedClickable(indication: nil, onLongClick: onLongPress, onClick: {}).background(Color(0xFF000000 | materialTerminalBackground)).onSizeChanged { width.value = $0.width }.nestedScroll(pull)) {
        Box(wraps ? Modifier.empty.fillMaxSize().verticalScroll(down).padding(horizontal: 12, vertical: 8)
                  : Modifier.empty.fillMaxSize().verticalScroll(down).horizontalScroll(sideways).padding(horizontal: 12, vertical: 8)) {
            Text(text, size: size, color: Color(0xFF000000 | materialTerminalText), fontFamily: terminalFont, lineHeight: .sp(size * 1.32), softWrap: wraps)
        }
        if !follows.value {
            SmallFloatingActionButton(onClick: { follows.value = true; down.scrollTo(down.maxValue) },
                                      modifier: Modifier.empty.align(.bottomEnd).padding(12), shape: .circle,
                                      containerColor: Color(0xFF33353A), contentColor: Color(0xFFE6E6E6)) {
                Icon(imageVector: downIcon, contentDescription: "To the end")
            }
        }
    }
}

private func terminalString(_ screen: TerminalScreen) -> AnnotatedString {
    let builder = AnnotatedString.Builder()
    for (index, line) in screen.lines.enumerated() {
        if index > 0 { builder.append("\n") }
        for run in line.runs {
            if run.style == .plain { builder.append(materialPlainSymbols(run.text)) }
            else { builder.withStyle(spanStyle(run.style)) { $0.append(materialPlainSymbols(run.text)) } }
        }
    }
    return builder.toAnnotatedString()
}

private func spanStyle(_ style: TerminalStyle) -> SpanStyle {
    let colors = materialColors(style)
    var decorations: [TextDecoration] = []
    if style.isUnderlined { decorations.append(.underline) }
    if style.isStruck { decorations.append(.lineThrough) }
    return SpanStyle(color: Color(0xFF000000 | colors.foreground).copy(alpha: Float(colors.opacity)),
                     fontWeight: style.isBold ? .bold : nil, fontStyle: style.isItalic ? .italic : nil,
                     background: colors.background.map { Color(0xFF000000 | $0) },
                     textDecoration: decorations.isEmpty ? nil : TextDecoration.combine(decorations))
}
