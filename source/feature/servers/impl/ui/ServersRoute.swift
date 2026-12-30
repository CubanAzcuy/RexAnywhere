import CoreNavigation
import CorePresenter
import SafeDI
import SwiftMultiplatform
import SwiftMultiplatformRuntime

/// `ServersScreen` is Apple's own, or the one Android and Linux share, in the folders apple and material.
@Composable
public func ServersRoute(_ presenters: Instantiator<ServersPresenter>, navigator: any Navigator) {
    ServersScreen(rememberPresenter { presenters.instantiate() }.present(navigator: navigator))
}
