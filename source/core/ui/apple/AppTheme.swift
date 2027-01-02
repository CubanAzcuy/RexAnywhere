import DataRexApi
import SwiftMultiplatform
import SwiftMultiplatformRuntime
import UIKit

/// iPhone, iPad and Mac: the system's own colours and type, which every control already has.
@Composable
public func AppTheme(_ content: @escaping () -> Void) { content() }

/// The system's dark colours whatever the appearance is, for the terminal: its fields and menus must be dark as it is.
@Composable
public func DarkTheme(_ content: @escaping () -> Void) {
    let dark = remember { ColorScheme.resolve(UITraitCollection(userInterfaceStyle: .dark)) }
    CompositionLocalProvider(LocalColorScheme.provides(dark), content: content)
}

/// White clock and battery while this is on screen.
@Composable
public func LightStatusBar() {
    let bars = LocalSystemBars.current
    DisposableEffect(true) {
        let before = bars.statusBarStyle
        bars.statusBarStyle = .lightContent
        return { bars.statusBarStyle = before }
    }
}

/// The status bar above a terminal's dark page: white clock and battery. Beside the list (iPad) there is one bar for both columns, and the list
/// follows the system, so the bar stays the system's there and this returns the ground to draw behind it above the terminal.
@Composable
public func TerminalStatusBar() -> Color? {
    #if !targetEnvironment(macCatalyst)
        if LocalAppColumn.current == .detail { return LocalColorScheme.current.groupedBackground }
    #endif
    LightStatusBar()
    return nil
}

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
