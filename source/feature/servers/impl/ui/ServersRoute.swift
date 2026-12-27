import CoreNavigation
import CorePresenter
import SafeDI
import SwiftMultiplatform
import SwiftMultiplatformRuntime

/// `ServersScreen` is each platform's own, in the folders android, apple and linux.
@Composable
public func ServersRoute(_ presenters: Instantiator<ServersPresenter>, navigator: any Navigator) {
    ServersScreen(rememberPresenter { presenters.instantiate() }.present(navigator: navigator))
}
