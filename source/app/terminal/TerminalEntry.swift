import CoreNavigation
import FeatureNewTerminalApi
import FeatureNewTerminalImpl
import FeaturePaneApi
import FeaturePaneImpl
import FeatureServersApi
import FeatureServersImpl
import FeatureSessionsApi
import FeatureSessionsImpl
import SwiftMultiplatformNavigation
import SwiftMultiplatformRuntime
import SwiftMultiplatformTerminal

/// A key that opens beside the list, and replaces what was there.
func isDetail(_ key: AnyNavKey) -> Bool { key.as(Pane.self) != nil || key.as(NewTerminal.self) != nil || key.as(PaneText.self) != nil }

/// A navigation key as its feature's route, with what that route needs of the app.
/// To add a screen: write its route in its feature's `terminal` folder, and add its case here.
@Composable
func TerminalEntry(_ wiring: TerminalWiring, key: AnyNavKey, navigator: any Navigator, canLeave: Bool, detail: AnyNavKey?) {
    if key.as(Servers.self) != nil {
        ServersRoute(wiring.serversPresenters, navigator: navigator, canLeave: canLeave)
    } else if key.as(Sessions.self) != nil {
        SessionsRoute(wiring.sessionsPresenters, navigator: navigator, shownTerminalId: detail?.as(Pane.self)?.terminalId, hasDetail: detail != nil)
    } else if let pane = key.as(Pane.self) {
        PaneRoute(wiring.panePresenters, key: pane, navigator: navigator)
    } else if let new = key.as(NewTerminal.self) {
        NewTerminalRoute(wiring.newTerminalPresenters, key: new, navigator: navigator)
    } else {
        // A screen the terminal has none of yet (the text to select from): it is taken away again.
        LaunchedEffect(0) { _ in navigator.back() }
        Text("This screen is not in the terminal yet.", style: .dim)
    }
}
