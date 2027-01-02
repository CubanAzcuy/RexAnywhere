import DataRexApi
import SwiftMultiplatform
import SwiftMultiplatformMaterial3
import SwiftMultiplatformRuntime

/// The terminal's history as styled monospaced text on the terminal's dark: one list of rows, which are only made while they show. It stays
/// at the end unless the reader has scrolled up, and then a button leads back. Near the top it asks for more, which is put above without
/// moving what is read. Wrapping, lines that only pad or rule the server's wider terminal are fitted to the phone first.
@Composable
public func TerminalView(
    _ history: TerminalHistory,
    wraps: Bool,
    _ modifier: Modifier = .empty,
    onTopReached: @escaping () -> Void = {},
    onEndReached: @escaping () -> Void = {},
    onFollowingChanged: @escaping (Bool) -> Void = { _ in },
    hasEndButton: Bool = true,
    onLongPress: (() -> Void)? = nil
) {
    let list = rememberLazyListState()
    let sideways = rememberScrollState()
    let place = remember { TerminalPlace(history) }
    let follows = remember { mutableStateOf(true) }, width = remember { mutableStateOf(CGFloat(0)) }
    let scroll = TerminalScroll(list: list, place: place, follows: follows)
    keepPlace(history, scroll)
    // The list's layout changes in every frame of a scroll; each of these runs the view again only when its answer changes.
    let atEndState = remember { computedStateOf { !list.canScrollForward } }
    let atTopState = remember { computedStateOf { !list.canScrollBackward } }
    FollowEnd(
        history,
        wraps: wraps,
        scroll,
        atEnd: atEndState,
        atTop: atTopState,
        onTopReached: onTopReached,
        onEndReached: onEndReached,
        onFollowingChanged: onFollowingChanged
    )
    RunCommands(history.command, count: history.rows.lines.count, scroll, onTopReached)
    let type = rememberTerminalType(history, wraps: wraps, width: width.value)
    let pull = rememberPull(history.hasEarlier, type, scroll, onTopReached)
    Box(
        modifier
            .combinedClickable(indication: nil, onLongClick: onLongPress, onClick: {})
            .background(Color(0xFF000000 | materialTerminalBackground))
            .onSizeChanged { width.value = $0.width }
            .nestedScroll(pull)
    ) {
        TerminalContent(history, wraps: wraps, type, list, sideways, atTop: atTopState)
        if hasEndButton, !follows.value, !atEndState.value {
            EndButton(
                Modifier.empty
                    .align(.bottomEnd)
                    .padding(12)
            ) {
                scroll.toEnd(history.rows.lines.count)
                onEndReached()
            }
        }
    }
}

/// Rows were put above, or dropped there: the list is moved by as many, so that what is read stays where it is.
private func keepPlace(_ history: TerminalHistory, _ scroll: TerminalScroll) {
    let place = scroll.place, list = scroll.list
    if history.generation != place.generation {
        place.generation = history.generation
        scroll.follows.value = true
        place.wasAway = false
    } else if history.base != place.base, !scroll.follows.value {
        let above = place.owesPage ? max(0, list.layoutInfo.visibleItemsInfo.count - 1) : 0
        list.requestScrollToItem(
            max(0, list.firstVisibleItemIndex + place.base - history.base - above),
            scrollOffset: list.firstVisibleItemScrollOffset
        )
        place.owesPage = false
    }
    place.base = history.base
}

/// Stays at the end while the reader does, tells when that changes, and asks for more near the top.
@Composable
private func FollowEnd(
    _ history: TerminalHistory,
    wraps: Bool,
    _ scroll: TerminalScroll,
    atEnd atEndState: ComputedState<Bool>,
    atTop atTopState: ComputedState<Bool>,
    onTopReached: @escaping () -> Void,
    onEndReached: @escaping () -> Void,
    onFollowingChanged: @escaping (Bool) -> Void
) {
    let list = scroll.list, place = scroll.place, follows = scroll.follows
    let screen = history.rows, count = screen.lines.count
    let scrollingState = remember { computedStateOf { list.isScrollInProgress } }
    let heightState = remember { computedStateOf { list.layoutInfo.viewportSize.height } }
    let scrolling = scrollingState.value, atEnd = atEndState.value,
        scrolls = !atTopState.value || !atEnd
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
    // Text that came, or a smaller room as when the keyboard opens, moves the end away: go after it.
    LaunchedEffect(TerminalEnd(lines: screen.lines, height: heightState.value, wraps: wraps)) { _ in
        if follows.value, count > 0 { list.scrollToItem(count - 1, scrollOffset: 100_000) }
    }
    LaunchedEffect(follows.value) { _ in onFollowingChanged(follows.value) }
    // Within about a screen of the top.
    let hasEarlier = history.hasEarlier
    let nearTop = remember(hasEarlier) {
        computedStateOf {
            !follows.value && hasEarlier
                && list.firstVisibleItemIndex < max(1, list.layoutInfo.visibleItemsInfo.count)
        }
    }
    let isNearTop = nearTop.value
    LaunchedEffect(TerminalTop(isNear: isNearTop, rows: count, base: history.base)) { _ in
        if isNearTop { onTopReached() }
    }
}

/// Does what the page's buttons ask of the list.
@Composable
private func RunCommands(
    _ command: TerminalCommand?,
    count: Int,
    _ scroll: TerminalScroll,
    _ onTopReached: @escaping () -> Void
) {
    let list = scroll.list, place = scroll.place, follows = scroll.follows
    LaunchedEffect(command?.number) { _ in
        guard let command, command.number != place.command else { return }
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
            scroll.toEnd(count)
        }
    }
}

/// The type's size and what follows from it for the room there is.
@Composable
private func rememberTerminalType(
    _ history: TerminalHistory,
    wraps: Bool,
    width: CGFloat
) -> TerminalType {
    let screen = history.rows
    let fontScale = LocalDensity.current.fontScale
    let size: CGFloat = wraps ? 13 : 12
    // The font is 0.6 of its size wide.
    let columns = wraps ? Int((width - 24) / (size * fontScale * 0.6)) : 0
    let longest = remember(screen.lines, wraps) {
        wraps ? 0 : screen.lines.reduce(0) { max($0, $1.text.unicodeScalars.count) }
    }
    let wide = max(width, CGFloat(longest) * size * 0.6 * fontScale + 32)
    // Room above the first row for the line that says more is coming.
    let room: CGFloat = history.isProgram || history.hasEarlier ? size * 1.32 * fontScale + 14 : 0
    return TerminalType(
        size: size,
        columns: columns,
        wide: wide,
        room: room,
        lineHeight: size * 1.32 * fontScale
    )
}

/// A pull at the top that the list cannot follow is a wish for older text.
@Composable
private func rememberPull(
    _ hasEarlier: Bool,
    _ type: TerminalType,
    _ scroll: TerminalScroll,
    _ onTopReached: @escaping () -> Void
) -> HistoryPull {
    let pull = remember { HistoryPull() }
    pull.notches.lineHeight = type.lineHeight
    pull.pulled = hasEarlier
        ? {
            scroll.follows.value = false
            if !scroll.list.canScrollBackward { scroll.place.owesPage = true }
            onTopReached()
        } : nil
    return pull
}

/// The lines above the list, the list itself, and the line that says more is coming.
@Composable
private func TerminalContent(
    _ history: TerminalHistory,
    wraps: Bool,
    _ type: TerminalType,
    _ list: LazyListState,
    _ sideways: ScrollState,
    atTop atTopState: ComputedState<Bool>
) {
    Column(Modifier.empty.fillMaxSize()) {
        for (index, line) in history.header.lines.enumerated() {
            key(index) {
                TerminalRow(
                    line,
                    size: type.size,
                    columns: type.columns,
                    wraps: false,
                    Modifier.empty.padding(horizontal: 12)
                )
            }
        }
        Box(
            Modifier.empty
                .weight(1)
                .fillMaxWidth()
        ) {
            TerminalLines(history, wraps: wraps, type, list, sideways)
            if history.isLoadingEarlier && atTopState.value {
                LoadingEarlier(
                    Modifier.empty
                        .align(.topCenter)
                        .padding(top: 12)
                )
            }
        }
    }
}

@Composable
private func TerminalLines(
    _ history: TerminalHistory,
    wraps: Bool,
    _ type: TerminalType,
    _ list: LazyListState,
    _ sideways: ScrollState
) {
    if wraps {
        TerminalList(
            history.rows,
            base: history.base,
            list: list,
            size: type.size,
            columns: type.columns,
            wraps: true,
            room: type.room,
            Modifier.empty.fillMaxSize()
        )
    } else {
        Box(
            Modifier.empty
                .fillMaxSize()
                .horizontalScroll(sideways)
        ) {
            TerminalList(
                history.rows,
                base: history.base,
                list: list,
                size: type.size,
                columns: 0,
                wraps: false,
                room: type.room,
                Modifier.empty
                    .width(type.wide)
                    .fillMaxHeight()
            )
        }
    }
}

@Composable
private func LoadingEarlier(_ modifier: Modifier = .empty) {
    Row(modifier, horizontalArrangement: .spacedBy(8), verticalAlignment: .center) {
        CircularProgressIndicator(
            modifier: Modifier.empty.size(14),
            color: Color(0xFFA9AFBC)
        )
        Text("Loading earlier…", size: 12, color: Color(0xFFA9AFBC))
    }
}

@Composable
private func EndButton(_ modifier: Modifier = .empty, onClick: @escaping () -> Void) {
    SmallFloatingActionButton(
        onClick: onClick,
        modifier: modifier,
        shape: .circle,
        containerColor: Color(0xFF33353A),
        contentColor: Color(0xFFE6E6E6)
    ) {
        Icon(imageVector: downIcon, contentDescription: "To the end")
    }
}

@Composable
private func TerminalList(
    _ screen: TerminalScreen,
    base: Int,
    list: LazyListState,
    size: CGFloat,
    columns: Int,
    wraps: Bool,
    room: CGFloat,
    _ modifier: Modifier = .empty
) {
    LazyColumn(
        modifier,
        state: list,
        contentPadding: EdgeInsets(start: 12, top: 8 + room, end: 12, bottom: 8)
    ) { scope in
        scope.items(count: screen.lines.count, key: { AnyHashable(base + $0) }) { index in
            TerminalRow(screen.lines[index], size: size, columns: columns, wraps: wraps, .empty)
        }
    }
}

/// One line, fitted and styled when it first shows and again only when it changes.
@Composable
private func TerminalRow(
    _ line: TerminalLine,
    size: CGFloat,
    columns: Int,
    wraps: Bool,
    _ modifier: Modifier = .empty
) {
    let measurer = rememberTextMeasurer(), density = LocalDensity.current
    let text = remember(line, columns) {
        terminalString(
            line,
            columns: columns,
            cells: CellSigns(measurer, size: size, fontScale: density.fontScale)
        )
    }
    Text(
        text,
        modifier: modifier,
        size: size,
        color: Color(0xFF000000 | materialTerminalText),
        fontFamily: terminalFont,
        lineHeight: .sp(size * 1.32),
        softWrap: wraps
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

/// The list and what the view keeps about where it is.
private struct TerminalScroll {
    var list: LazyListState
    var place: TerminalPlace
    var follows: MutableState<Bool>

    /// Goes to the newest text and stays there.
    func toEnd(_ count: Int) {
        follows.value = true
        place.wasAway = false
        list.scrollToItem(max(0, count - 1), scrollOffset: 100_000)
    }
}

private struct TerminalType {
    var size: CGFloat
    var columns: Int
    var wide, room, lineHeight: CGFloat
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

private func terminalString(_ line: TerminalLine, columns: Int, cells: CellSigns) -> AnnotatedString
{
    let fitted = columns > 0
        ? materialFit(TerminalScreen(lines: [line]), columns: columns).lines.first ?? line : line
    if fitted.runs.isEmpty { return AnnotatedString(" ") }
    let builder = AnnotatedString.Builder()
    for run in fitted.runs {
        for piece in materialCellPieces(run.text) {
            var style = run.style == .plain ? nil : spanStyle(run.style)
            if piece.count == 1, let character = piece.first, materialIsCellSign(character) {
                style = cells.style(piece, over: style ?? SpanStyle())
            }
            if let style {
                builder.withStyle(style) { $0.append(piece) }
            } else {
                builder.append(piece)
            }
        }
    }
    return builder.toAnnotatedString()
}

/// Fits a sign into one cell, whatever font the phone draws it with: its width is measured there.
private struct CellSigns {
    var measurer: TextMeasurer
    var size, fontScale: CGFloat

    init(_ measurer: TextMeasurer, size: CGFloat, fontScale: CGFloat) {
        self.measurer = measurer
        self.size = size
        self.fontScale = fontScale
    }

    func style(_ sign: String, over base: SpanStyle) -> SpanStyle {
        // Ten of them, so that rounding hardly counts. The measurer answers in points, not pixels.
        let wide = measurer.measure(
            String(repeating: sign, count: 10),
            style: TextStyle(fontSize: .sp(size), fontFamily: terminalFont),
            softWrap: false
        ).size.width
        let fit = materialCellFit(
            advance: Double(wide) / 10 / Double(fontScale),
            cell: Double(size) * 0.6
        )
        var style = base
        style.textGeometricTransform = TextGeometricTransform(scaleX: CGFloat(fit.scaleX))
        style.letterSpacing = .sp(CGFloat(fit.spacing))
        return style
    }
}

private func spanStyle(_ style: TerminalStyle) -> SpanStyle {
    let colors = materialColors(style)
    var decorations: [TextDecoration] = []
    if style.isUnderlined { decorations.append(.underline) }
    if style.isStruck { decorations.append(.lineThrough) }
    return SpanStyle(
        color: Color(0xFF000000 | colors.foreground).copy(alpha: Float(colors.opacity)),
        fontWeight: style.isBold ? .bold : nil,
        fontStyle: style.isItalic ? .italic : nil,
        background: colors.background.map { Color(0xFF000000 | $0) },
        textDecoration: decorations.isEmpty ? nil : TextDecoration.combine(decorations)
    )
}
