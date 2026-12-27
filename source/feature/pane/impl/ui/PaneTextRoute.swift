import CoreNavigation
import CorePresenter
import FeaturePaneApi
import SafeDI
import SwiftMultiplatform
import SwiftMultiplatformRuntime

/// `PaneTextScreen` is each platform's own, in the folders android, apple and linux.
@Composable
public func PaneTextRoute(_ presenters: Instantiator<PaneTextPresenter>, key: PaneText, navigator: any Navigator) {
    PaneTextScreen(rememberPresenter { presenters.instantiate(key) }.present(navigator: navigator))
}
