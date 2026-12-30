import DataRexApi
import SwiftMultiplatformRuntime
import SwiftMultiplatformTerminal

/// How far back the reader is in a terminal's text, in rows from its end. 0 follows the end.
public final class TerminalTextScroll {
    private let state = mutableStateOf(0)
    /// What the last drawing measured: the rows there are beyond one page, and the rows of a page.
    var most = 0, page = 1

    public init() {}

    /// Snapshot state.
    public var back: Int { state.value }
    public var isAtTop: Bool { state.value >= most }

    /// PageUp and PageDown move by a page, End goes back to following. True when the key was one of them.
    @discardableResult public func handle(_ key: Key) -> Bool {
        switch key {
        case .pageUp: set(state.value + max(1, page - 1))
        case .pageDown: set(state.value - max(1, page - 1))
        case .end: set(0)
        default: return false
        }
        return true
    }

    private func set(_ back: Int) {
        let next = max(0, min(most, back))
        if next != state.value { state.value = next }
    }
}

/// A terminal's text with its colours, the end of it at the bottom: what fits of `lines`, long lines going on in the next row.
@Composable
public func TerminalTextView(_ screen: TerminalScreen, scroll: TerminalTextScroll, modifier: Modifier = Modifier()) {
    let lines = TerminalTextRows.withoutEmptyEnd(screen.lines), palette = screen.palette, back = scroll.back
    Draw(modifier, size: { columns, rows in (columns, rows) }) { scope in
        scroll.page = scope.height
        scroll.most = max(0, TerminalTextRows.count(lines, width: scope.width) - scope.height)
        let rows = TerminalTextRows.tail(lines, width: scope.width, height: scope.height, back: min(back, scroll.most))
        for (number, row) in rows.enumerated() {
            var column = 0
            for run in row {
                let style = run.style
                var look: TextStyle = []
                if style.isBold { look.insert(.bold) }
                if style.isDim { look.insert(.dim) }
                if style.isItalic { look.insert(.italic) }
                if style.isUnderlined { look.insert(.underline) }
                if style.isInverse { look.insert(.inverse) }
                scope.write(run.text, column: column, row: number, color: style.foreground.map { Color($0.hex(in: palette)) },
                            background: style.background.map { Color($0.hex(in: palette)) }, style: look)
                column += textWidth(run.text)
            }
        }
    }
}
