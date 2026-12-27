import DataRexApi
import SwiftMultiplatform
import SwiftMultiplatformRuntime

/// iPhone, iPad and Mac: the system's own colours and type, which every control already has.
@Composable
public func AppTheme(_ content: @escaping () -> Void) { content() }

/// The colour that says what a terminal's program is doing.
@Composable
public func statusColor(_ terminal: RexTerminal) -> Color {
    let colors = LocalColorScheme.current
    switch terminal.status?.state {
    case .blocked: return colors.orange
    case .working: return colors.blue
    case .done: return colors.green
    case .error: return colors.red
    case .idle, nil: return colors.tertiaryLabel
    }
}

/// A terminal in a list: a dot for its status, its name, and what it is doing below.
@Composable
public func TerminalRow(_ terminal: RexTerminal, onClick: @escaping () -> Void) {
    ListRow(title: terminal.name, subtitle: terminalDetail(terminal), showsChevron: true, onClick: onClick, trailing: {
        Box(Modifier.empty.size(10).background(statusColor(terminal), shape: .circle))
    })
}
