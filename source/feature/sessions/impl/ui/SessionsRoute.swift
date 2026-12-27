import CoreNavigation
import CorePresenter
import SafeDI
import SwiftMultiplatform
import SwiftMultiplatformRuntime

/// `SessionsScreen` is each platform's own, in the folders android, apple and linux.
@Composable
public func SessionsRoute(_ presenters: Instantiator<SessionsPresenter>, navigator: any Navigator) {
    SessionsScreen(rememberPresenter { presenters.instantiate() }.present(navigator: navigator))
}
