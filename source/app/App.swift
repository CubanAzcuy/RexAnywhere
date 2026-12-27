import CoreNavigation
import CorePresenter
import CoreRex
import CoreUI
import CoreWebSocket
import DataRexApi
import DataRexImpl
import DataServersApi
import DataServersImpl
import FeatureNewTerminalApi
import FeatureNewTerminalImpl
import FeaturePaneApi
import FeaturePaneImpl
import FeatureServersApi
import FeatureServersImpl
import FeatureSessionsApi
import FeatureSessionsImpl
import SafeDI
import SwiftMultiplatform
import SwiftMultiplatformNavigation
import SwiftMultiplatformNavigationUI
import SwiftMultiplatformRuntime

/// The root of the app's dependencies: what is here, everything below can receive. SafeDI writes `init()`, which makes them all, and the build
/// fails when something is missing. Each platform's start makes one.
@Instantiable(isRoot: true)
public final class AppComponent: Instantiable {
    @Instantiated let webSockets: any WebSocketDialer
    @Instantiated let rexClient: RexClient
    @Instantiated let rex: any RexRepository
    @Instantiated let servers: any ServersRepository
    @Instantiated let toaster: Toaster

    // Each screen gets a new one when it opens.
    @Instantiated let serversPresenter: Instantiator<ServersPresenter>
    @Instantiated let sessionsPresenter: Instantiator<SessionsPresenter>
    @Instantiated let panePresenter: Instantiator<PanePresenter>
    @Instantiated let newTerminalPresenter: Instantiator<NewTerminalPresenter>

    /// Holds what the screens on the back stack keep (`rememberRetained`). It is here because the app lives longer than an Android activity.
    let retained = SimpleViewModelStoreOwner()

    public init(webSockets: any WebSocketDialer, rexClient: RexClient, rex: any RexRepository, servers: any ServersRepository, toaster: Toaster,
                serversPresenter: Instantiator<ServersPresenter>, sessionsPresenter: Instantiator<SessionsPresenter>, panePresenter: Instantiator<PanePresenter>,
                newTerminalPresenter: Instantiator<NewTerminalPresenter>) {
        self.webSockets = webSockets
        self.rexClient = rexClient
        self.rex = rex
        self.servers = servers
        self.toaster = toaster
        self.serversPresenter = serversPresenter
        self.sessionsPresenter = sessionsPresenter
        self.panePresenter = panePresenter
        self.newTerminalPresenter = newTerminalPresenter
        // The server of last time, at once: by the first frame it is already connecting.
        if servers.current == nil, let here = rexServerOfThisComputer() {
            servers.save(SavedServer(address: here, name: "This computer"))
            servers.setCurrent(here)
        }
        if let address = servers.current { rex.connect(to: address) }
    }
}

/// The whole app, the same on every platform. Each screen on the back stack has its own saved and retained state, which go when the screen does.
/// `AppTheme` is the platform's look and `AppNavigation` shows the stack in the platform's way.
@Composable
public func App(_ component: AppComponent) {
    let keys = remember {
        let keys = NavKeyRegistry()             // to read a saved back stack
        keys.register(Servers.self)
        keys.register(Sessions.self)
        keys.register(Pane.self)
        keys.register(NewTerminal.self)
        return keys
    }
    let first: AnyNavKey = component.servers.current == nil ? AnyNavKey(Servers()) : AnyNavKey(Sessions())
    let backStack = rememberNavBackStack(keys: [first], registry: keys)
    let retained = rememberViewModelStoreNavEntryDecorator(viewModelStoreOwner: component.retained)
    let twoColumns = hasTwoColumns()

    AppTheme {
        Box(Modifier.empty.fillMaxSize()) {
            AppNavigation(backStack, decorators: [rememberSaveableStateHolderNavEntryDecorator(), retained], entry: entryProvider {
                $0.entry(Servers.self, metadata: { _ in [NavMetadata.paneRole: PaneRole.list] }) { ServersRoute(component.serversPresenter, navigator: navigator(backStack, for: $0, twoColumns)) }
                $0.entry(Sessions.self, metadata: { _ in [NavMetadata.paneRole: PaneRole.list] }) { SessionsRoute(component.sessionsPresenter, navigator: navigator(backStack, for: $0, twoColumns)) }
                $0.entry(Pane.self, metadata: { _ in [NavMetadata.paneRole: PaneRole.detail] }) { PaneRoute(component.panePresenter, key: $0, navigator: navigator(backStack, for: $0, twoColumns)) }
                $0.entry(NewTerminal.self, metadata: { _ in [NavMetadata.paneRole: PaneRole.detail] }) { NewTerminalRoute(component.newTerminalPresenter, key: $0, navigator: navigator(backStack, for: $0, twoColumns)) }
            })
            ToastHost(component.toaster)
        }
    }
}

/// Room for a terminal beside the list, by Android's window size classes: at least medium both ways. A phone has one column, also on its
/// side. It is the window that counts, not the device: a narrow window has one column.
@Composable
func hasTwoColumns() -> Bool {
    currentWindowAdaptiveInfoV2().windowSizeClass.isAtLeastBreakpoint(widthDpBreakpoint: WindowSizeClass.WIDTH_DP_MEDIUM_LOWER_BOUND,
                                                                      heightDpBreakpoint: WindowSizeClass.HEIGHT_DP_MEDIUM_LOWER_BOUND)
}

/// Each route gets a navigator of its own; its presenter decides where to go. A terminal and the form for a new one are the details.
private func navigator(_ backStack: NavBackStack, for screen: some NavKey, _ hasTwoColumns: Bool) -> BackStackNavigator {
    BackStackNavigator(backStack, screen: AnyNavKey(screen), hasTwoColumns: hasTwoColumns) { $0.as(Pane.self) != nil || $0.as(NewTerminal.self) != nil }
}
