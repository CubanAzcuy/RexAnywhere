import CorePresenter
import DataRexApi
import DataServersApi

public struct ServersState: UiState, Codable {
    /// What is typed in the field.
    public var address = ""
    /// The sign-in a proxy in front of the server asks for; both empty when there is none.
    public var user = "", password = ""
    public var servers: [SavedServer] = []
    /// Why the typed address can't be used; empty when it can.
    public var problem = ""
    /// The address of the saved server that is being changed in the field; nil when a new one is typed.
    public var editing: String?
    /// The setting "Notify when a terminal waits".
    public var notifies = true
    /// The setting is on, but the system does not let the app notify.
    public var notificationsOff = false
    /// The link to the server in use: why it failed is told beside the server with that address.
    public var link = RexLink.none

    public init(address: String = "", servers: [SavedServer] = [], problem: String = "", notifies: Bool = true) {
        self.address = address
        self.servers = servers
        self.problem = problem
        self.notifies = notifies
    }
}

public enum ServersEvent: UiEvent {
    case addressChanged(String)
    case userChanged(String)
    case passwordChanged(String)
    case connectClicked
    case serverClicked(SavedServer)
    case editClicked(SavedServer)
    case removeClicked(SavedServer)
    case notifiesChanged(Bool)
}
