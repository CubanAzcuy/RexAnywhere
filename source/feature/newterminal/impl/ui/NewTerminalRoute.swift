import CoreNavigation
import CorePresenter
import FeatureNewTerminalApi
import SafeDI
import SwiftMultiplatform
import SwiftMultiplatformRuntime

/// `NewTerminalScreen` is each platform's own, in the folders android, apple and linux.
@Composable
public func NewTerminalRoute(_ presenters: Instantiator<NewTerminalPresenter>, key: NewTerminal, navigator: any Navigator) {
    NewTerminalScreen(rememberPresenter { presenters.instantiate(key) }.present(navigator: navigator))
}
