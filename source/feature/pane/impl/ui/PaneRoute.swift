import CoreNavigation
import CorePresenter
import FeaturePaneApi
import SafeDI
import SwiftMultiplatform
import SwiftMultiplatformRuntime

/// `PaneScreen` is Apple's own, or the one Android and Linux share, in the folders apple and material.
@Composable
public func PaneRoute(_ presenters: Instantiator<PanePresenter>, key: Pane, navigator: any Navigator) {
    PaneScreen(rememberPresenter { presenters.instantiate(key) }.present(navigator: navigator))
}
