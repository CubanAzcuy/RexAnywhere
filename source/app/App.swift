import CoreNavigation
import CorePresenter
import CoreRex
import CoreUI
import CoreWebSocket
import DataAlerts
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
import SwiftMultiplatformMaterial3
import SwiftMultiplatformNavigation
import SwiftMultiplatformNavigationUI
import SwiftMultiplatformPlatformBridge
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
    @Instantiated let copier: Copier
    @Instantiated let sender: TerminalSender
    @Instantiated let alertSystem: any AlertSystem
    @Instantiated let alerts: AlertWatcher

    // Each screen gets a new one when it opens.
    @Instantiated let serversPresenter: Instantiator<ServersPresenter>
    @Instantiated let sessionsPresenter: Instantiator<SessionsPresenter>
    @Instantiated let panePresenter: Instantiator<PanePresenter>
    @Instantiated let newTerminalPresenter: Instantiator<NewTerminalPresenter>
    @Instantiated let paneTextPresenter: Instantiator<PaneTextPresenter>

    /// Holds what the screens on the back stack keep (`rememberRetained`). It is here because the app lives longer than an Android activity.
    let retained = SimpleViewModelStoreOwner()

    public init(
        webSockets: any WebSocketDialer,
        rexClient: RexClient,
        rex: any RexRepository,
        servers: any ServersRepository,
        toaster: Toaster,
        copier: Copier,
        sender: TerminalSender,
        alertSystem: any AlertSystem,
        alerts: AlertWatcher,
        serversPresenter: Instantiator<ServersPresenter>,
        sessionsPresenter: Instantiator<SessionsPresenter>,
        panePresenter: Instantiator<PanePresenter>,
        newTerminalPresenter: Instantiator<NewTerminalPresenter>,
        paneTextPresenter: Instantiator<PaneTextPresenter>
    ) {
        self.webSockets = webSockets
        self.rexClient = rexClient
        self.rex = rex
        self.servers = servers
        self.toaster = toaster
        self.copier = copier
        self.sender = sender
        self.alertSystem = alertSystem
        self.alerts = alerts
        self.serversPresenter = serversPresenter
        self.sessionsPresenter = sessionsPresenter
        self.panePresenter = panePresenter
        self.newTerminalPresenter = newTerminalPresenter
        self.paneTextPresenter = paneTextPresenter
        // The server of last time, at once: by the first frame it is already connecting.
        if servers.current == nil, let here = rexServerOfThisComputer() {
            servers.save(SavedServer(address: here))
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
        let keys = NavKeyRegistry()  // to read a saved back stack
        keys.register(Servers.self)
        keys.register(Sessions.self)
        keys.register(Pane.self)
        keys.register(NewTerminal.self)
        keys.register(PaneText.self)
        return keys
    }
    let first: AnyNavKey =
        component.servers.current == nil ? AnyNavKey(Servers()) : AnyNavKey(Sessions())
    let backStack = rememberNavBackStack(keys: [first], registry: keys)
    let retained = rememberViewModelStoreNavEntryDecorator(viewModelStoreOwner: component.retained)
    let twoColumns = hasTwoColumns()

    AppTheme {
        Box(Modifier.empty.fillMaxSize()) {
            AppNavigation(
                backStack,
                decorators: [rememberSaveableStateHolderNavEntryDecorator(), retained],
                entry: entryProvider {
                    $0.entry(Servers.self, metadata: { _ in [NavMetadata.paneRole: PaneRole.list] })
                    {
                        ServersRoute(
                            component.serversPresenter,
                            navigator: navigator(backStack, for: $0, twoColumns)
                        )
                    }
                    $0.entry(
                        Sessions.self,
                        metadata: { _ in [NavMetadata.paneRole: PaneRole.sidebar] }
                    ) {
                        SessionsRoute(
                            component.sessionsPresenter,
                            navigator: navigator(backStack, for: $0, twoColumns)
                        )
                    }
                    $0.entry(Pane.self, metadata: { _ in [NavMetadata.paneRole: PaneRole.detail] })
                    {
                        PaneRoute(
                            component.panePresenter,
                            key: $0,
                            navigator: navigator(backStack, for: $0, twoColumns)
                        )
                    }
                    $0.entry(
                        NewTerminal.self,
                        metadata: { _ in [NavMetadata.paneRole: PaneRole.detail] }
                    ) {
                        NewTerminalRoute(
                            component.newTerminalPresenter,
                            key: $0,
                            navigator: navigator(backStack, for: $0, twoColumns)
                        )
                    }
                    $0.entry(
                        PaneText.self,
                        metadata: { _ in [NavMetadata.paneRole: PaneRole.detail] }
                    ) {
                        PaneTextRoute(
                            component.paneTextPresenter,
                            key: $0,
                            navigator: navigator(backStack, for: $0, twoColumns)
                        )
                    }
                }
            )
            CopyHost(component.copier, component.toaster)
            ToastHost(component.toaster)
            AlertEffects(component, backStack)
        }
    }
}

/// What the notifications need from the screens: whether the app is in front and with which terminal, where a tapped one leads, and the
/// system's permission.
@Composable
private func AlertEffects(_ component: AppComponent, _ backStack: NavBackStack) {
    let open = openTerminalId(backStack.keys.last)
    LifecycleStartEffect(true) {
        component.alerts.start()
        // After the notification's "Disconnect" the app connects again once it is looked at.
        if component.rex.link == .none, let address = component.servers.current {
            component.rex.connect(to: address)
        }
        component.alerts.retryConnection()
        return {}
    }
    LifecycleStartEffect(open ?? "") {
        component.alerts.showing(open)
        return { component.alerts.showing(nil) }
    }
    if let id = component.alerts.requested.value {
        LaunchedEffect(id) { _ in
            backStack.setKeys([AnyNavKey(Sessions()), AnyNavKey(Pane(terminalId: id))])
            component.alerts.requested.value = nil
        }
    }
    let permission = rememberPermissionState(.notifications) { status in
        // Only an answer counts. A request that failed says nothing here, and one put away unanswered leaves `denied`: both are asked again.
        if status != .denied && status != .unavailable {
            component.servers.setAskedForNotifications()
        }
        component.alerts.retryConnection()
    }
    if let status = permission.status {
        SideEffect {
            component.servers.setNotificationsBlocked(
                [.denied, .shouldShowRationale, .permanentlyDenied].contains(status)
            )
        }
    }
    var isConnected = false
    if case .connected = component.rex.link { isConnected = true }
    // Asked the first time a server has answered, until there is an answer. A no is not asked about again.
    if isConnected && permission.status == .denied && component.servers.notifiesWhenWaiting
        && !component.servers.askedForNotifications
    {
        LaunchedEffect(true) { _ in
            permission.launchPermissionRequest()
        }
    }
}

/// Room for a terminal beside the list, by Android's window size classes: at least medium both ways. A phone has one column, also on its
/// side. It is the window that counts, not the device: a narrow window has one column.
@Composable
func hasTwoColumns() -> Bool {
    currentWindowAdaptiveInfoV2().windowSizeClass.isAtLeastBreakpoint(
        widthDpBreakpoint: WindowSizeClass.WIDTH_DP_MEDIUM_LOWER_BOUND,
        heightDpBreakpoint: WindowSizeClass.HEIGHT_DP_MEDIUM_LOWER_BOUND
    )
}

/// Each route gets a navigator of its own; its presenter decides where to go. A terminal and the form for a new one are the details.
private func navigator(_ backStack: NavBackStack, for screen: some NavKey, _ hasTwoColumns: Bool)
    -> BackStackNavigator
{
    BackStackNavigator(
        backStack,
        screen: AnyNavKey(screen),
        hasTwoColumns: hasTwoColumns,
        isDetail: {
            $0.as(Pane.self) != nil || $0.as(NewTerminal.self) != nil || $0.as(PaneText.self) != nil
        },
        isOnTop: { $0.as(PaneText.self) != nil }
    )
}

/// The terminal a screen shows, as itself or as its text.
func openTerminalId(_ key: AnyNavKey?) -> String? {
    key?.as(Pane.self)?.terminalId ?? key?.as(PaneText.self)?.terminalId
}
