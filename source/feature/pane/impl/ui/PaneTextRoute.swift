import CoreNavigation
import CorePresenter
import FeaturePaneApi
import SafeDI
import SwiftMultiplatform
import SwiftMultiplatformRuntime

/// `PaneTextScreen` is Apple's own, or the one Android and Linux share, in the folders apple and material.
@Composable
public func PaneTextRoute(_ presenters: Instantiator<PaneTextPresenter>, key: PaneText, navigator: any Navigator) {
    PaneTextScreen(rememberPresenter { presenters.instantiate(key) }.present(navigator: navigator))
}
