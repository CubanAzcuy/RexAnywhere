import CoreNavigation
import CorePresenter
import SafeDI
import SwiftMultiplatformRuntime

/// The saved servers and the field for another. `canLeave`: there is a screen under this one to go back to.
@Composable
public func ServersRoute(_ presenters: Instantiator<ServersPresenter>, navigator: any Navigator, canLeave: Bool) {
    let screen = rememberPresenter { presenters.instantiate() }.present(navigator: navigator)
    ServersPanel(screen.state, screen.eventSink, onBack: canLeave ? { navigator.back() } : nil)
}
