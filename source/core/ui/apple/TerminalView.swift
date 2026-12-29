import DataRexApi
import Foundation
import SwiftMultiplatform
import SwiftMultiplatformRuntime

/// The ground of a terminal's screen: the server theme's, else ours.
public func terminalGround(_ screen: TerminalScreen) -> Color { Color(0xFF000000 | (screen.palette?.groundColor ?? terminalScreenBackground)) }

/// The terminal's text in its colours, on the dark ground. It stays at the end until the reader goes up, and then offers to go back there.
/// `wraps` false keeps every line whole and scrolls sideways, in smaller type. `hasEndButton` false is for where the page has its own
/// buttons in that corner.
@Composable
public func TerminalView(_ screen: TerminalScreen, wraps: Bool, modifier: Modifier = .empty, textSize: CGFloat? = nil, lineHeight: CGFloat? = nil,
                         insets: EdgeInsets = EdgeInsets(start: 10, top: 8, end: 10, bottom: 8), family: FontFamily? = nil,
                         onHistoryScroll: ((Int) -> Void)? = nil, hasEndButton: Bool = true, onLongPress: (() -> Void)? = nil) {
    let size = textSize ?? (wraps ? 13 : 12)
    let text = remember(screen) { TerminalLines(screen.last(400)) }
    let list = rememberLazyListState()
    let follows = remember { mutableStateOf(true) }, wasScrolling = remember { mutableStateOf(false) }, width = remember { mutableStateOf(CGFloat(0)) }
    let scrolling = list.isScrollInProgress, atEnd = !list.canScrollForward
    // Only the reader's own scrolling says whether to stay at the end; new text must not.
    SideEffect {
        if scrolling || wasScrolling.value { follows.value = atEnd }
        wasScrolling.value = scrolling
    }
    LaunchedEffect(TerminalEnd(lines: text.lines, height: list.layoutInfo.viewportSize.height, wraps: wraps)) { _ in
        if follows.value, !text.lines.isEmpty { list.scrollToItem(text.lines.count - 1, scrollOffset: 100_000) }
    }
    // A monospaced sign is a bit over 0.6 of the type's size wide.
    let scale = LocalDensity.current.fontScale
    let wide = max(width.value, CGFloat(text.columns) * size * 0.62 * scale + insets.left + insets.right + 4)
    let look = TerminalType(size: size, lineHeight: lineHeight ?? size * 1.3, color: Color(0xFF000000 | (screen.palette?.textColor ?? terminalScreenForeground)), insets: insets,
                            family: family)
    let pull = remember { HistoryPull() }
    pull.notches.lineHeight = look.lineHeight * scale
    pull.send = onHistoryScroll
    Box(modifier.combinedClickable(indication: nil, onLongClick: onLongPress, onClick: {}).background(terminalGround(screen)).onSizeChanged { width.value = $0.width }.nestedScroll(pull)) {
        if wraps {
            TerminalList(text.lines, rules: text.rules, list: list, type: look, wraps: true, modifier: Modifier.empty.fillMaxSize())
        } else {
            Box(Modifier.empty.fillMaxSize().horizontalScroll(rememberScrollState())) {
                TerminalList(text.lines, rules: text.rules, list: list, type: look, wraps: false, modifier: Modifier.empty.width(wide).fillMaxHeight())
            }
        }
        if hasEndButton, !follows.value, !atEnd {
            RoundButton("arrow.down", label: "To the end", background: Color(0xFF2A2F3A), tint: .white, size: 44,
                        modifier: Modifier.empty.align(.bottomEnd).padding(12)) {
                follows.value = true
                list.scrollToItem(max(0, text.lines.count - 1), scrollOffset: 100_000)
            }
        }
    }
}

@Composable
private func TerminalList(_ lines: [AnnotatedString], rules: Set<Int>, list: LazyListState, type: TerminalType, wraps: Bool, modifier: Modifier) {
    LazyColumn(modifier, state: list, contentPadding: type.insets) { scope in
        scope.items(count: lines.count) { index in
            Text(lines[index], size: type.size, fontDesign: type.family == nil ? .monospaced : nil, color: type.color, fontFamily: type.family, lineHeight: .sp(type.lineHeight),
                 softWrap: wraps && !rules.contains(index), maxLines: rules.contains(index) ? 1 : .max)
        }
    }
}

private struct TerminalType {
    var size, lineHeight: CGFloat
    var color: Color
    var insets: EdgeInsets
    var family: FontFamily?
}

private struct TerminalEnd: Hashable {
    var lines: [AnnotatedString]
    var height: CGFloat
    var wraps: Bool
}

/// The screen as styled lines, made once for each change.
private struct TerminalLines {
    var lines: [AnnotatedString]
    /// Which lines are drawn rules.
    var rules: Set<Int>
    /// Signs in the longest line.
    var columns: Int

    init(_ screen: TerminalScreen) {
        lines = screen.lines.map { annotatedLine($0, screen.palette) }
        rules = Set(screen.lines.indices.filter { isRule(screen.lines[$0].text) })
        columns = screen.lines.reduce(0) { max($0, $1.text.unicodeScalars.count) }
    }
}

private func annotatedLine(_ line: TerminalLine, _ palette: TerminalPalette?) -> AnnotatedString {
    if line.runs.isEmpty { return AnnotatedString(" ") }
    let text = AnnotatedString.Builder()
    for run in line.runs {
        text.withStyle(spanStyle(run.style, palette)) { $0.append(textPresentation(run.text)) }
    }
    return text.toAnnotatedString()
}

private func spanStyle(_ style: TerminalStyle, _ palette: TerminalPalette?) -> SpanStyle {
    let ink = terminalInk(foreground: style.foreground?.hex(in: palette), background: style.background?.hex(in: palette), isDim: style.isDim, isInverse: style.isInverse,
                          screenText: palette?.textColor ?? terminalScreenForeground, screenGround: palette?.groundColor ?? terminalScreenBackground,
                          keeping: palette == nil ? nil : 1.6)
    var decoration = TextDecoration.none
    if style.isUnderlined { decoration = decoration + .underline }
    if style.isStruck { decoration = decoration + .lineThrough }
    return SpanStyle(color: Color(0xFF000000 | ink.foreground).copy(alpha: Float(ink.opacity)), fontWeight: style.isBold ? .bold : nil,
                     fontStyle: style.isItalic ? .italic : nil, background: ink.background.map { Color(0xFF000000 | $0) }, textDecoration: decoration)
}
