import CoreNavigation
import CorePresenter
import DataRexApi
import DataServersApi
import FeatureSessionsApi
import SafeDI
import SwiftMultiplatformRuntime

/// Chooses the server. Connecting itself is the repository's work, and the sessions screen shows how it goes.
@Instantiable
public struct ServersPresenter: Presenter, Instantiable {
    @Received private let rex: any RexRepository
    @Received private let servers: any ServersRepository

    public init(rex: any RexRepository, servers: any ServersRepository) {
        self.rex = rex
        self.servers = servers
    }

    @Composable
    public func present(navigator: any Navigator) -> Screen<ServersState, ServersEvent> {
        let state = rememberRetainedSaveable { ServersState() }

        let eventSink = rememberEventSink { (event: ServersEvent) in
            switch event {
            case .addressChanged(let text): state.update { $0.address = text; $0.problem = "" }
            case .connectClicked:
                guard let endpoint = RexEndpoint(state.value.address) else {
                    state.update { $0.problem = "Type the server's address, such as https://rex.my-tailnet.ts.net or 100.64.0.7:7777." }
                    return
                }
                servers.save(SavedServer(address: endpoint.text))
                state.update { $0.address = "" }
                open(endpoint.text, navigator)
            case .serverClicked(let server): open(server.address, navigator)
            case .removeClicked(let server):
                if rex.link.address == server.address { rex.disconnect() }
                servers.remove(server)
            case .notifiesChanged(let notifies): servers.setNotifiesWhenWaiting(notifies)
            }
        }
        return Screen(state.value.copy {
            $0.servers = servers.all
            $0.link = rex.link
            $0.notifies = servers.notifiesWhenWaiting
            $0.notificationsOff = servers.notifiesWhenWaiting && servers.areNotificationsBlocked
        }, eventSink)
    }

    private func open(_ address: String, _ navigator: any Navigator) {
        servers.setCurrent(address)
        // Choosing a server that failed tries it again: some failures are not retried by themselves.
        if case .failed = rex.link { rex.connect(to: address) } else if rex.link.address != address { rex.connect(to: address) }
        navigator.goTo(Sessions())
    }
}
