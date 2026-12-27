import CorePresenter
import CoreUI
import DataServersApi
import SwiftMultiplatform
import SwiftMultiplatformRuntime

/// iPhone, iPad and Mac: how to connect, the address, a large button, and the servers used before.
@Composable
func ServersScreen(_ screen: Screen<ServersState, ServersEvent>) {
    let state = screen.state, send = screen.eventSink
    NavigationTitle("Rex Servers", displayMode: .inline)
    List {
        ServersIntro()
        AddressSection(state, send)
        ConnectButton(isEnabled: !state.address.isEmpty) { send(.connectClicked) }
        if !state.servers.isEmpty {
            Section("Saved servers") {
                for server in state.servers {
                    key(server.id) { ServerRow(server, send) }
                }
            }
        }
    }
}

@Composable
private func ServersIntro() {
    let colors = LocalColorScheme.current
    Text("Connect to a Rex server. Enter its address, such as one on your tailnet.", modifier: Modifier.empty.fillMaxWidth().padding(start: 24, top: 8, end: 24), size: 16, color: colors.secondaryLabel, textAlign: .center)
}

@Composable
private func AddressSection(_ state: ServersState, _ send: EventSink<ServersEvent>) {
    let colors = LocalColorScheme.current
    Section {
        TextField("https://rex.my-tailnet.ts.net", text: Binding(get: { state.address }, set: { send(.addressChanged($0)) }),
                  keyboardOptions: KeyboardOptions(capitalization: .none, autoCorrectEnabled: false, keyboardType: .uri, imeAction: .go),
                  keyboardActions: KeyboardActions(onGo: { send(.connectClicked) }))
    }
    if !state.problem.isEmpty {
        Text(state.problem, modifier: Modifier.empty.fillMaxWidth().padding(horizontal: 32), size: 14, color: colors.red)
    }
}

@Composable
private func ConnectButton(isEnabled: Bool, onClick: @escaping () -> Void) {
    Button("Connect", modifier: Modifier.empty.fillMaxWidth().padding(horizontal: 16), style: .borderedProminent, controlSize: .large,
           enabled: isEnabled, borderShape: .capsule, onClick: onClick)
}

@Composable
private func ServerRow(_ server: SavedServer, _ send: EventSink<ServersEvent>) {
    let colors = LocalColorScheme.current
    let items = [MenuItem("Remove", systemImage: "trash", role: .destructive) { send(.removeClicked(server)) }]
    SwipeActions(trailing: [SwipeAction("Remove", systemImage: "trash", role: .destructive) { send(.removeClicked(server)) }]) {
        ContextMenu(items: items) {
            Row(Modifier.empty.fillMaxWidth().heightIn(min: 56).clickable(role: .button) { send(.serverClicked(server)) }.padding(horizontal: 16, vertical: 8),
                horizontalArrangement: .spacedBy(12), verticalAlignment: .center) {
                Box(Modifier.empty.size(32).background(colors.tint, shape: .continuous(8)), contentAlignment: .center) {
                    Icon(systemName: "server.rack", contentDescription: nil, pointSize: 16, weight: .semibold, tint: .white)
                }
                Text(server.title, modifier: Modifier.empty.weight(1), size: 17, color: colors.label, overflow: .ellipsis, softWrap: false, maxLines: 1)
                Icon(systemName: "chevron.right", contentDescription: nil, pointSize: 13, weight: .semibold, tint: colors.tertiaryLabel)
            }
        }
    }
}
