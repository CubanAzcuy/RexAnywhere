import CoreTerminalUI
import SwiftMultiplatformRuntime
import SwiftMultiplatformTerminal

let ownTerminalWords = "This is the terminal you are looking through. Its text is not shown inside itself, and nothing is sent to it."

/// In place of the terminal this command runs in.
@Composable
func OwnTerminalPanel() {
    let focus = LocalPanelFocus.current
    let isActive = focus.side == .detail
    let keys: (KeyEvent) -> Bool = { event in
        if event.key == .tab || event.key == .backTab || event.key == .left { focus.toList(); return true }
        return false
    }
    BackHandler(enabled: isActive) { focus.toList() }
    Panel("You are here", modifier: Modifier.fillMaxSize(), color: isActive ? .cyan : nil) {
        key(isActive) {
            Column(Modifier.fillMaxSize(), spacing: 1) {
                Text(ownTerminalWords, modifier: isActive ? Modifier.focusable(highlight: false).focusedWhenShown().onKeyEvent(keys) : Modifier())
                if isActive { Text("esc back", style: .dim) }
            }
        }
    }
}
