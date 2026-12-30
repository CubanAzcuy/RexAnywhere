import CorePresenter
import CoreTerminalUI
import DataRexApi
import DataServersApi
import FeatureNewTerminalImpl
import FeaturePaneImpl
import FeatureServersImpl
import FeatureSessionsImpl
import SafeDI

/// What the terminal app is made of: the same presenters as every other render, over the repositories it was given. Made by hand
/// and not by SafeDI's tree, because the folder, the server and whether it only reads are chosen when the command starts.
public struct TerminalWiring {
    public let rex: any RexRepository
    public let servers: any ServersRepository
    public let toaster = Toaster()
    public let copier = Copier()
    public let notices = TerminalNotices()
    public let focus = PanelFocus()
    /// The Rex terminal the command runs in, nil outside Rex.
    public let ownTerminalId: String?
    public let readOnly: Bool

    let serversPresenters: Instantiator<ServersPresenter>
    let sessionsPresenters: Instantiator<SessionsPresenter>
    let panePresenters: Instantiator<PanePresenter>
    let newTerminalPresenters: Instantiator<NewTerminalPresenter>

    public init(rex: any RexRepository, servers: any ServersRepository, ownTerminalId: String? = nil, readOnly: Bool = false) {
        self.rex = rex
        self.servers = servers
        self.ownTerminalId = ownTerminalId
        self.readOnly = readOnly
        let toaster = toaster, copier = copier
        let sender = TerminalSender(rex: rex, toaster: toaster)
        serversPresenters = Instantiator { ServersPresenter(rex: rex, servers: servers) }
        sessionsPresenters = Instantiator { SessionsPresenter(rex: rex, servers: servers, toaster: toaster) }
        panePresenters = Instantiator { key in PanePresenter(key: key, rex: rex, toaster: toaster, copier: copier, sender: sender) }
        newTerminalPresenters = Instantiator { key in NewTerminalPresenter(key: key, rex: rex) }
    }
}
