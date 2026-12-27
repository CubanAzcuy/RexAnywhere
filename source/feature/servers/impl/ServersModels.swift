import CorePresenter
import DataRexApi
import DataServersApi

public struct ServersState: UiState, Codable {
    /// What is typed in the field.
    public var address = ""
    public var servers: [SavedServer] = []
    /// Why the typed address can't be used; empty when it can.
    public var problem = ""

    public init(address: String = "", servers: [SavedServer] = [], problem: String = "") {
        self.address = address
        self.servers = servers
        self.problem = problem
    }
}

public enum ServersEvent: UiEvent {
    case addressChanged(String)
    case connectClicked
    case serverClicked(SavedServer)
    case removeClicked(SavedServer)
}
