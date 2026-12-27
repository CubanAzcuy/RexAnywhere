import CorePresenter
import CoreUI
import DataServersApi
import Foundation
import SwiftMultiplatform
import SwiftMultiplatformRuntime

/// iPhone, iPad and Mac: how to connect, the address, a large button, and the servers used before.
@Composable
func ServersScreen(_ screen: Screen<ServersState, ServersEvent>) {
    let state = screen.state, send = screen.eventSink
    let colors = LocalColorScheme.current
    NavigationTitle("Rex Servers", displayMode: .inline)
    GroupedPage {
        Text("Connect to a Rex server. Enter its address, such as one on your tailnet.", modifier: Modifier.empty.fillMaxWidth().padding(horizontal: 12),
             size: 16, color: colors.secondaryLabel, textAlign: .center)
        AddressCard(state, send)
        WideButton("Connect") { send(.connectClicked) }
        if !state.servers.isEmpty {
            CardGroup("Saved servers") {
                for (index, server) in state.servers.enumerated() {
                    key(server.id) {
                        if index > 0 { Hairline(inset: 60) }
                        ServerRow(server, send)
                    }
                }
            }
        }
    }
}

@Composable
private func AddressCard(_ state: ServersState, _ send: EventSink<ServersEvent>) {
    let colors = LocalColorScheme.current
    Column(Modifier.empty.fillMaxWidth(), verticalArrangement: .spacedBy(8)) {
        Card {
            CardField("https://rex.my-tailnet.ts.net", text: state.address,
                      keyboardOptions: KeyboardOptions(capitalization: .none, autoCorrectEnabled: false, keyboardType: .uri, imeAction: .go),
                      onChange: { send(.addressChanged($0)) }, onGo: { send(.connectClicked) })
        }
        if !state.problem.isEmpty {
            Text(state.problem, modifier: Modifier.empty.padding(horizontal: 16), size: 14, color: colors.red)
        }
    }
}

@Composable
private func ServerRow(_ server: SavedServer, _ send: EventSink<ServersEvent>) {
    let colors = LocalColorScheme.current
    let items = [MenuItem("Remove", systemImage: "trash", role: .destructive) { send(.removeClicked(server)) }]
    SwipeActions(trailing: [SwipeAction("Remove", systemImage: "trash", role: .destructive) { send(.removeClicked(server)) }]) {
        ContextMenu(items: items) {
            Row(Modifier.empty.fillMaxWidth().heightIn(min: 56).background(colors.secondaryGroupedBackground).clickable(role: .button) { send(.serverClicked(server)) }.padding(horizontal: 16, vertical: 8),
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
