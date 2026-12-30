import CoreNavigation
import CorePresenter
import SafeDI
import SwiftMultiplatform
import SwiftMultiplatformRuntime

/// `SessionsScreen` is Apple's own, or the one Android and Linux share, in the folders apple and material.
@Composable
public func SessionsRoute(_ presenters: Instantiator<SessionsPresenter>, navigator: any Navigator) {
    SessionsScreen(rememberPresenter { presenters.instantiate() }.present(navigator: navigator))
}
