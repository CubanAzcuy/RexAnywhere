import CorePresenter
import CoreTerminalUI
import DataServersApi
import SwiftMultiplatformRuntime
import SwiftMultiplatformTerminal

@Composable
func ServersPanel(_ state: ServersState, _ send: EventSink<ServersEvent>, onBack: (() -> Void)?) {
    let list = rememberListState()
    let servers = state.servers
    let removing = remember { mutableStateOf(nil as SavedServer?) }
    let selected = servers.indices.contains(list.selected) ? servers[list.selected] : servers.last
    let keys: (KeyEvent) -> Bool = { event in
        if list.handle(event.key, count: servers.count) { return true }
        switch event.key {
        case .enter: if let selected { send(.serverClicked(selected)) }
        case .character("d"), .delete: removing.value = selected
        default: return false
        }
        return true
    }

    if let onBack { BackHandler(enabled: removing.value == nil, onBack: onBack) }
    Panel("Servers", modifier: Modifier.fillMaxSize(), color: .cyan) {
        // A new node takes the keys again after a question was answered; with no server saved, the field has them.
        key(removing.value == nil, servers.isEmpty) {
            Column(Modifier.fillMaxSize()) {
                SavedServerList(servers, state: list, keys: keys)
                AddressEntry(state.address, problem: state.problem, isAlone: servers.isEmpty, send)
                Spacer(Modifier.weight(1))
                Text(
                    servers.isEmpty
                        ? "enter connect"
                        : "enter connect  d remove  tab list or field"
                            + (onBack == nil ? "" : "  esc back"),
                    style: .dim,
                    maxLines: 1
                )
            }
        }
        if let server = removing.value {
            ConfirmDialog(
                "Remove server",
                "Forget \(server.title)? Nothing on the server changes.",
                yes: "remove"
            ) { yes in
                removing.value = nil
                if yes { send(.removeClicked(server)) }
            }
        }
    }
}

@Composable
private func SavedServerList(
    _ servers: [SavedServer],
    state list: ListState,
    keys: @escaping (KeyEvent) -> Bool
) {
    if servers.isEmpty {
        Text(
            "No server is saved. Type the address of a Rex server: host:port, an https address, or the path of its socket."
        )
    } else {
        SelectableList(
            servers,
            id: \.address,
            state: list,
            modifier: Modifier
                .fillMaxWidth()
                .height(min(servers.count, 10))
                .focusable(highlight: false)
                .focusedWhenShown()
                .onKeyEvent(keys)
        ) { server, isSelected in
            Row(spacing: 2) {
                Text(server.title, style: isSelected ? .bold : [], maxLines: 1)
                if !server.name.isEmpty || server.title != server.shown {
                    Text(server.shown, modifier: Modifier.weight(1), style: .dim, maxLines: 1)
                }
            }
        }
    }
}

/// The field for a new server's address, and what is wrong with it.
@Composable
private func AddressEntry(
    _ address: String,
    problem: String,
    isAlone: Bool,
    _ send: EventSink<ServersEvent>
) {
    Column {
        Spacer(Modifier.height(1))
        Text("Address", style: .bold)
        TextField(
            address,
            onValueChange: { send(.addressChanged($0)) },
            modifier: isAlone
                ? Modifier
                    .fillMaxWidth()
                    .focusedWhenShown() : Modifier.fillMaxWidth(),
            placeholder: "mac-mini:7777",
            onSubmit: { send(.connectClicked) }
        )
        if !problem.isEmpty { Text(problem, color: .red, maxLines: 3) }
    }
}
