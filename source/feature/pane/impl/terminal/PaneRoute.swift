import CoreNavigation
import CorePresenter
import CoreTerminalUI
import FeaturePaneApi
import SafeDI
import SwiftMultiplatformRuntime

/// One terminal: its text, and the reply, the answers to its question and the keys to send it. The terminal this command runs in
/// is not opened: its text would hold itself, and a reply would be typed into this very screen.
@Composable
public func PaneRoute(_ presenters: Instantiator<PanePresenter>, key: Pane, navigator: any Navigator) {
    if LocalOwnTerminalId.current == key.terminalId {
        OwnTerminalPanel()
    } else {
        let screen = rememberPresenter { presenters.instantiate(key) }.present(navigator: navigator)
        PanePanel(screen.state, screen.eventSink)
    }
}
