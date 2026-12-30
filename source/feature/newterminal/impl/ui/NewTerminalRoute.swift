import CoreNavigation
import CorePresenter
import FeatureNewTerminalApi
import SafeDI
import SwiftMultiplatform
import SwiftMultiplatformRuntime

/// `NewTerminalScreen` is Apple's own, or the one Android and Linux share, in the folders apple and material.
@Composable
public func NewTerminalRoute(_ presenters: Instantiator<NewTerminalPresenter>, key: NewTerminal, navigator: any Navigator) {
    NewTerminalScreen(rememberPresenter { presenters.instantiate(key) }.present(navigator: navigator))
}
