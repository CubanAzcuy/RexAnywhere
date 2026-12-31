import CoreHostApi
import CoreHostImpl
import CoreRex
import CoreWebSocket
import DataRexApi
import DataRexImpl
import DataRexReadOnly
import DataServersApi
import DataServersFile
import SwiftMultiplatformRuntime
import SwiftMultiplatformTerminal

/// The name of the terminal's own data folder, and of the desktop app's, which it never opens.
let terminalAppName = "rexanywhere-terminal"
let desktopAppName = "dev.rexanywhere.app"

/// The command `rexanywhere`: chooses the data folder and the server, makes the app and draws it.
public func runRexAnywhere() -> Never {
    let options = ToolOptions("rexanywhere", version: "0.1", summary: "RexAnywhere in a terminal: a Rex server's sessions, tabs and terminals, to read and to answer.")
        .option("server", placeholder: "ADDRESS", help: "The Rex server to connect to: host:port, an https address, or unix:// and the path of its socket. Saved for the next time. Without it: the server used last, else the Rex this terminal runs in.")
        .option("data", placeholder: "FOLDER", help: "Where the terminal keeps its saved servers. It has a folder of its own by default, and never uses the desktop app's.")
        .flag("read-only", help: "Only look: nothing is typed, sent, started or closed on the server.")
    // The screen is drawn on standard output: the connection's log lines would land on top of it.
    logSink = { _ in }
    runTerminal(options, fullscreen: true) { options in
        let terminal = LocalTerminal.current
        let made = remember { makeWiring(server: options["server"], dataFolder: options["data"], readOnly: options.has("read-only")) }
        switch made {
        case .success(let wiring):
            if terminal.isInteractive {
                RexAnywhereTerminal(wiring)
            } else {
                LaunchedEffect(0) { _ in terminal.fail("rexanywhere needs a terminal: it has no output to pipe yet.") }
            }
        case .failure(let refused):
            LaunchedEffect(0) { _ in terminal.fail("\(refused)") }
        }
    }
}

struct NotAnAddress: Error, CustomStringConvertible {
    var given: String
    /// What was given may hold a password, so then it is not repeated.
    var description: String { "\(given.contains("@") ? "That" : given) is not a server's address. Give host:port, an https address, or unix:// and the path of a socket." }
}

/// The folder first: the saved servers are read where `DataFolderChoice` says, and nowhere else.
private func makeWiring(server: String?, dataFolder: String?, readOnly: Bool) -> Result<TerminalWiring, any Error> {
    let folder: DataFolderChoice
    do { folder = try DataFolderChoice(asked: dataFolder, appName: terminalAppName, desktopAppName: desktopAppName, folders: SystemDataFolders()) } catch { return .failure(error) }
    var address: String?
    if let server {
        guard let endpoint = RexEndpoint(server) else { return .failure(NotAnAddress(given: server)) }
        address = endpoint.text
    }
    let servers = FileServers(folder: folder.path)
    let live = LiveRexRepository(webSockets: PlatformWebSockets.instantiate(), rexClient: RexClient.instantiate())
    let wiring = TerminalWiring(rex: readOnly ? ReadOnlyRex(live) : live, servers: servers, ownTerminalId: rexTerminalOfThisCommand(), readOnly: readOnly)
    connectAtStart(wiring, asked: address, here: rexServerOfThisComputer())
    return .success(wiring)
}

/// Connects to the server asked for, else the one used last, else the Rex this terminal runs in; with none of them the list of
/// servers is the first screen.
func connectAtStart(_ wiring: TerminalWiring, asked: String?, here: String?) {
    let servers = wiring.servers
    if let asked, !asked.isEmpty {
        if !servers.all.contains(where: { $0.address == asked }) { servers.save(SavedServer(address: asked)) }
        servers.setCurrent(asked)
    } else if servers.current == nil, let here {
        servers.save(SavedServer(address: here, name: "This computer"))
        servers.setCurrent(here)
    }
    if let current = servers.current { wiring.rex.connect(to: current) }
}
