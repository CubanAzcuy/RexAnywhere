import DataRexApi
import SwiftMultiplatform
import SwiftMultiplatformRuntime

/// Material 3, light or dark as the system says.
@Composable
public func AppTheme(_ content: @escaping () -> Void) {
    MaterialTheme(colorScheme: LocalColorScheme.current.isDark ? darkColors : lightColors, content: content)
}
private let darkColors = darkColorScheme(primary: Color(0xFF9ECAFF), onPrimary: Color(0xFF003258), secondary: Color(0xFFFFB86C))
private let lightColors = lightColorScheme(primary: Color(0xFF1F6FB5), secondary: Color(0xFFB25E00))

@Composable
public func AppTopBar(_ title: String, onBack: (() -> Void)? = nil, actions: @escaping () -> Void = {}) {
    TopAppBar(title: { Text(title, overflow: .ellipsis, maxLines: 1) },
              navigationIcon: { if let onBack { IconButton(onClick: onBack) { Icon(imageVector: arrowBackIcon, contentDescription: "Back") } } },
              actions: actions)
}

/// Material's "arrow back", "add" and "more vert".
public let arrowBackIcon = icon("ArrowBack", "M20 11H7.83l5.59-5.59L12 4l-8 8 8 8 1.41-1.41L7.83 13H20v-2z", autoMirror: true)
public let addIcon = icon("Add", "M19 13h-6v6h-2v-6H5v-2h6V5h2v6h6v2z")
public let moreIcon = icon("MoreVert", "M12 8c1.1 0 2-.9 2-2s-.9-2-2-2-2 .9-2 2 .9 2 2 2zm0 2c-1.1 0-2 .9-2 2s.9 2 2 2 2-.9 2-2-.9-2-2-2zm0 6c-1.1 0-2 .9-2 2s.9 2 2 2 2-.9 2-2-.9-2-2-2z")

private func icon(_ name: String, _ path: String, autoMirror: Bool = false) -> ImageVector {
    ImageVector.Builder(name: name, defaultWidth: 24, defaultHeight: 24, viewportWidth: 24, viewportHeight: 24, autoMirror: autoMirror)
        .addPath(addPathNodes(path), fill: SolidColor(.black)).build()
}

/// The colour that says what a terminal's program is doing.
@Composable
public func statusColor(_ terminal: RexTerminal) -> Color {
    let colors = MaterialThemeValues.colorScheme
    switch terminal.status?.state {
    case .blocked: return Color(0xFFF08C00)
    case .working: return colors.primary
    case .done: return Color(0xFF2F9E44)
    case .error: return colors.error
    case .idle, nil: return colors.outlineVariant
    }
}

/// A terminal in a list: a dot for its status, its name, and what it is doing below.
@Composable
public func TerminalRow(_ terminal: RexTerminal, onClick: @escaping () -> Void) {
    let detail = terminalDetail(terminal)
    ListItem(onClick: onClick, leadingContent: { Box(Modifier.empty.size(12).background(statusColor(terminal), shape: .circle)) },
             supportingContent: detail.isEmpty ? nil : { Text(detail, overflow: .ellipsis, maxLines: 2) }) {
        Text(terminal.name, overflow: .ellipsis, maxLines: 1)
    }
}
