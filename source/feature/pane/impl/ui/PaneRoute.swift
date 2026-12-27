import CoreNavigation
import CorePresenter
import FeaturePaneApi
import SafeDI
import SwiftMultiplatform
import SwiftMultiplatformRuntime

/// `PaneScreen` is each platform's own, in the folders android, apple and linux.
@Composable
public func PaneRoute(_ presenters: Instantiator<PanePresenter>, key: Pane, navigator: any Navigator) {
    PaneScreen(rememberPresenter { presenters.instantiate(key) }.present(navigator: navigator))
}
