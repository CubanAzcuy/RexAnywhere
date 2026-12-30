import CoreNavigation
import CorePresenter
import FeatureNewTerminalApi
import SafeDI
import SwiftMultiplatformRuntime

/// The form for a new terminal: a new tab of a session, or a new session.
@Composable
public func NewTerminalRoute(_ presenters: Instantiator<NewTerminalPresenter>, key: NewTerminal, navigator: any Navigator) {
    let screen = rememberPresenter { presenters.instantiate(key) }.present(navigator: navigator)
    NewTerminalPanel(screen.state, screen.eventSink)
}
