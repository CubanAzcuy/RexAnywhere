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
            handle(event, state, navigator)
        }
        return Screen(
            state.value.copy {
                $0.servers = servers.all
                $0.link = rex.link
                $0.notifies = servers.notifiesWhenWaiting
                $0.notificationsOff = servers.notifiesWhenWaiting && servers.areNotificationsBlocked
            },
            eventSink
        )
    }

    private func handle(
        _ event: ServersEvent,
        _ state: MutableState<ServersState>,
        _ navigator: any Navigator
    ) {
        switch event {
        case .addressChanged(let text):
            state.update {
                $0.address = text; $0.problem = ""; if text.isEmpty { $0.editing = nil }
            }
        case .userChanged(let text):
            state.update {
                $0.user = text; $0.problem = ""
            }
        case .passwordChanged(let text):
            state.update {
                $0.password = text; $0.problem = ""
            }
        case .connectClicked: connect(state, navigator)
        case .serverClicked(let server): open(server.address, navigator)
        // With its password, in the field that hides it: a wrong one is what there is to change.
        case .editClicked(let server):
            let endpoint = RexEndpoint(server.address)
            state.update {
                $0.address = endpoint?.signingIn(user: "", password: "").text ?? server.address
                $0.user = endpoint?.signIn?.user ?? ""
                $0.password = endpoint?.signIn?.password ?? ""
                $0.editing = server.address
                $0.problem = ""
            }
        case .removeClicked(let server):
            if rex.link.address == server.address { rex.disconnect() }
            servers.remove(server)
        case .notifiesChanged(let notifies): servers.setNotifiesWhenWaiting(notifies)
        }
    }

    /// The typed address and sign-in become a saved server, and it is connected to.
    private func connect(_ state: MutableState<ServersState>, _ navigator: any Navigator) {
        guard let typed = RexEndpoint(state.value.address) else {
            state.update {
                $0.problem =
                    "Type the server's address, such as https://rex.my-tailnet.ts.net or 100.64.0.7:7777."
            }
            return
        }
        guard !state.value.user.isEmpty || state.value.password.isEmpty else {
            state.update { $0.problem = "A password needs its user name." }
            return
        }
        // The fields win over a sign-in typed into the address; without them that one stays.
        let endpoint = state.value.user.isEmpty
            ? typed
            : typed.signingIn(user: state.value.user, password: state.value.password)
        // A changed server takes the place of what it was, with its name.
        let was = servers.all.first {
            $0.address == state.value.editing && $0.address != endpoint.text
        }
        if let was {
            if rex.link.address == was.address { rex.disconnect() }
            servers.remove(was)
        }
        servers.save(SavedServer(address: endpoint.text, name: was?.name ?? ""))
        state.update {
            $0.address = ""; $0.user = ""; $0.password = ""; $0.editing = nil
        }
        open(endpoint.text, navigator)
    }

    private func open(_ address: String, _ navigator: any Navigator) {
        servers.setCurrent(address)
        // Choosing a server that failed tries it again: some failures are not retried by themselves.
        if case .failed = rex.link {
            rex.connect(to: address)
        } else if rex.link.address != address {
            rex.connect(to: address)
        }
        navigator.goTo(Sessions())
    }
}
