import DataRexApi
import Foundation
import SwiftMultiplatform
import SwiftMultiplatformCupertino
import SwiftMultiplatformRuntime

/// The ground of a terminal's screen: the server theme's, else ours.
public func terminalGround(_ screen: TerminalScreen) -> Color {
    Color(0xFF000000 | (screen.palette?.groundColor ?? terminalScreenBackground))
}

/// The terminal's history in its colours, on the dark ground: one list of rows, which are only made while they show. It stays at the end
/// until the reader goes up, and then offers to go back there. Near the top it asks for more, which is put above without moving what is
/// read. `wraps` false keeps every line whole and scrolls sideways, in smaller type. `hasEndButton` false is for where the page has its own
/// buttons in that corner.
@Composable
public func TerminalView(
    _ history: TerminalHistory,
    wraps: Bool,
    modifier: Modifier = .empty,
    textSize: CGFloat? = nil,
    lineHeight: CGFloat? = nil,
    insets: EdgeInsets = EdgeInsets(start: 10, top: 8, end: 10, bottom: 8),
    family: FontFamily? = nil,
    onTopReached: @escaping () -> Void = {},
    onEndReached: @escaping () -> Void = {},
    onFollowingChanged: @escaping (Bool) -> Void = { _ in },
    hasEndButton: Bool = true,
    onLongPress: (() -> Void)? = nil
) {
    let size = textSize ?? (wraps ? 13 : 12)
    let screen = history.rows, count = screen.lines.count
    let list = rememberLazyListState()
    let place = remember { TerminalPlace(history) }
    let follows = remember { mutableStateOf(true) }, width = remember { mutableStateOf(CGFloat(0)) }
    // Rows were put above, or dropped there: the list is moved by as many, so that what is read stays where it is.
    if history.generation != place.generation {
        place.generation = history.generation
        follows.value = true
        place.wasAway = false
    } else if history.base != place.base, !follows.value {
        let above = place.owesPage ? max(0, list.layoutInfo.visibleItemsInfo.count - 1) : 0
        list.requestScrollToItem(
            max(0, list.firstVisibleItemIndex + place.base - history.base - above),
            scrollOffset: list.firstVisibleItemScrollOffset
        )
        place.owesPage = false
    }
    place.base = history.base
    let scrolling = list.isScrollInProgress, atEnd = !list.canScrollForward,
        scrolls = list.canScrollBackward || list.canScrollForward
    // Only the reader's own scrolling says whether to stay at the end; new text must not.
    SideEffect {
        if scrolls, scrolling || place.wasScrolling {
            follows.value = atEnd
            if !atEnd {
                place.wasAway = true
            } else if place.wasAway {
                place.wasAway = false
                onEndReached()
            }
        }
        place.wasScrolling = scrolling
    }
    LaunchedEffect(
        TerminalEnd(lines: screen.lines, height: list.layoutInfo.viewportSize.height, wraps: wraps)
    ) { _ in
        if follows.value, count > 0 { list.scrollToItem(count - 1, scrollOffset: 100_000) }
    }
    LaunchedEffect(follows.value) { _ in onFollowingChanged(follows.value) }
    // Within about a screen of the top.
    let isNearTop =
        !follows.value && history.hasEarlier
        && list.firstVisibleItemIndex < max(1, list.layoutInfo.visibleItemsInfo.count)
    LaunchedEffect(TerminalTop(isNear: isNearTop, rows: count, base: history.base)) { _ in
        if isNearTop { onTopReached() }
    }
    LaunchedEffect(history.command?.number) { _ in
        guard let command = history.command, command.number != place.command else { return }
        place.command = command.number
        let page = list.layoutInfo.viewportSize.height * 0.85
        switch command.kind {
        case .pageUp:
            follows.value = false
            if list.canScrollBackward {
                await list.animateScrollBy(-page)
            } else {
                place.owesPage = true
                onTopReached()
            }
        case .pageDown:
            await list.animateScrollBy(page)
            if !list.canScrollForward { follows.value = true }
        case .end:
            follows.value = true
            place.wasAway = false
            list.scrollToItem(max(0, count - 1), scrollOffset: 100_000)
        }
    }
    // A monospaced sign is a bit over 0.6 of the type's size wide.
    let scale = LocalDensity.current.fontScale
    let columns = remember(screen.lines, wraps) {
        wraps ? 0 : screen.lines.reduce(0) { max($0, $1.text.unicodeScalars.count) }
    }
    let wide = max(
        width.value,
        CGFloat(columns) * size * 0.62 * scale + insets.left + insets.right + 4
    )
    let height = lineHeight ?? size * 1.3
    // Room above the first row for the line that says more is coming.
    let room = history.isProgram || history.hasEarlier ? height * scale + 14 : 0
    let look = TerminalType(
        size: size,
        lineHeight: height,
        color: Color(0xFF000000 | (screen.palette?.textColor ?? terminalScreenForeground)),
        insets: EdgeInsets(
            start: insets.left,
            top: insets.top + room,
            end: insets.right,
            bottom: insets.bottom
        ),
        family: family
    )
    let pull = remember { HistoryPull() }
    pull.notches.lineHeight = height * scale
    pull.pulled = history.hasEarlier
        ? {
            follows.value = false
            if !list.canScrollBackward { place.owesPage = true }
            onTopReached()
        } : nil
    Box(
        modifier
            .combinedClickable(indication: nil, onLongClick: onLongPress, onClick: {})
            .background(terminalGround(screen))
            .onSizeChanged { width.value = $0.width }
            .nestedScroll(pull)
    ) {
        Column(Modifier.empty.fillMaxSize()) {
            for (index, line) in history.header.lines.enumerated() {
                key(index) {
                    TerminalRow(
                        line,
                        screen.palette,
                        type: look,
                        wraps: false,
                        modifier: Modifier.empty.padding(start: insets.left, end: insets.right)
                    )
                }
            }
            Box(
                Modifier.empty
                    .weight(1)
                    .fillMaxWidth()
            ) {
                if wraps {
                    TerminalList(
                        screen,
                        base: history.base,
                        list: list,
                        type: look,
                        wraps: true,
                        modifier: Modifier.empty.fillMaxSize()
                    )
                } else {
                    Box(
                        Modifier.empty
                            .fillMaxSize()
                            .horizontalScroll(rememberScrollState())
                    ) {
                        TerminalList(
                            screen,
                            base: history.base,
                            list: list,
                            type: look,
                            wraps: false,
                            modifier: Modifier.empty
                                .width(wide)
                                .fillMaxHeight()
                        )
                    }
                }
                if history.isLoadingEarlier && !list.canScrollBackward {
                    Row(
                        Modifier.empty
                            .align(.topCenter)
                            .padding(top: insets.top + 4),
                        horizontalArrangement: .spacedBy(8),
                        verticalAlignment: .center
                    ) {
                        ProgressView()
                        Text("Loading earlier…", size: 12, color: Color(0xFF9AA0AC))
                    }
                }
            }
        }
        if hasEndButton, !follows.value, !atEnd {
            RoundButton(
                "arrow.down",
                label: "To the end",
                background: Color(0xFF2A2F3A),
                tint: .white,
                size: 44,
                modifier: Modifier.empty
                    .align(.bottomEnd)
                    .padding(12)
            ) {
                follows.value = true
                place.wasAway = false
                list.scrollToItem(max(0, count - 1), scrollOffset: 100_000)
                onEndReached()
            }
        }
    }
}

@Composable
private func TerminalList(
    _ screen: TerminalScreen,
    base: Int,
    list: LazyListState,
    type: TerminalType,
    wraps: Bool,
    modifier: Modifier
) {
    LazyColumn(modifier, state: list, contentPadding: type.insets) { scope in
        scope.items(count: screen.lines.count, key: { AnyHashable(base + $0) }) { index in
            TerminalRow(
                screen.lines[index],
                screen.palette,
                type: type,
                wraps: wraps,
                modifier: .empty
            )
        }
    }
}

/// One line, styled when it first shows and again only when it changes.
@Composable
private func TerminalRow(
    _ line: TerminalLine,
    _ palette: TerminalPalette?,
    type: TerminalType,
    wraps: Bool,
    modifier: Modifier
) {
    let text = remember(line, palette) { annotatedLine(line, palette) }
    let isDrawnRule = remember(line) { isRule(line.text) }
    Text(
        text,
        modifier: modifier,
        size: type.size,
        fontDesign: type.family == nil ? .monospaced : nil,
        color: type.color,
        fontFamily: type.family,
        lineHeight: .sp(type.lineHeight),
        softWrap: wraps && !isDrawnRule,
        maxLines: isDrawnRule ? 1 : .max
    )
}

/// What the view keeps between one drawing and the next, which draws nothing by itself.
private final class TerminalPlace {
    var base, generation: Int
    var command: Int?
    var wasScrolling = false
    /// The reader has left the end by scrolling.
    var wasAway = false
    /// A page up was asked for with nothing above yet.
    var owesPage = false

    init(_ history: TerminalHistory) {
        base = history.base
        generation = history.generation
        command = history.command?.number
    }
}

private struct TerminalType {
    var size, lineHeight: CGFloat
    var color: Color
    var insets: EdgeInsets
    var family: FontFamily?
}

private struct TerminalEnd: Hashable {
    var lines: [TerminalLine]
    var height: CGFloat
    var wraps: Bool
}

private struct TerminalTop: Hashable {
    var isNear: Bool
    var rows, base: Int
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
    let ink = terminalInk(
        foreground: style.foreground?.hex(in: palette),
        background: style.background?.hex(in: palette),
        isDim: style.isDim,
        isInverse: style.isInverse,
        screenText: palette?.textColor ?? terminalScreenForeground,
        screenGround: palette?.groundColor ?? terminalScreenBackground,
        keeping: palette == nil ? nil : 1.6
    )
    var decoration = TextDecoration.none
    if style.isUnderlined { decoration = decoration + .underline }
    if style.isStruck { decoration = decoration + .lineThrough }
    return SpanStyle(
        color: Color(0xFF000000 | ink.foreground).copy(alpha: Float(ink.opacity)),
        fontWeight: style.isBold ? .bold : nil,
        fontStyle: style.isItalic ? .italic : nil,
        background: ink.background.map { Color(0xFF000000 | $0) },
        textDecoration: decoration
    )
}
