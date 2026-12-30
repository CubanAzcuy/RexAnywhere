import CoreNavigation
import CorePresenter
import SafeDI
import SwiftMultiplatformRuntime

/// The tree of a server's sessions, tabs and terminals. `shownTerminalId` is the terminal open beside it, which the tree follows;
/// `hasDetail` says whether anything is open there.
@Composable
public func SessionsRoute(_ presenters: Instantiator<SessionsPresenter>, navigator: any Navigator, shownTerminalId: String?, hasDetail: Bool) {
    let screen = rememberPresenter { presenters.instantiate() }.present(navigator: navigator)
    SessionsPanel(screen.state, screen.eventSink, shownTerminalId: shownTerminalId, hasDetail: hasDetail)
}
