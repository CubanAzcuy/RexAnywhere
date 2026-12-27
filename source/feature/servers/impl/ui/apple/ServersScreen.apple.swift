import CorePresenter
import CoreUI
import DataServersApi
import SwiftMultiplatform
import SwiftMultiplatformRuntime

/// iPhone, iPad and Mac: a grouped list, the field first.
@Composable
func ServersScreen(_ screen: Screen<ServersState, ServersEvent>) {
    let state = screen.state, send = screen.eventSink
    NavigationTitle("Rex Servers")
    List {
        Section("Add a server", footer: state.problem.isEmpty ? "The address of a Rex server you can reach, such as one on your tailnet." : state.problem) {
            TextField("https://rex.my-tailnet.ts.net", text: Binding(get: { state.address }, set: { send(.addressChanged($0)) }),
                      keyboardOptions: KeyboardOptions(capitalization: .none, autoCorrectEnabled: false, keyboardType: .uri, imeAction: .go),
                      keyboardActions: KeyboardActions(onGo: { send(.connectClicked) }))
            Button("Connect", style: .borderless, enabled: !state.address.isEmpty) { send(.connectClicked) }
        }
        if !state.servers.isEmpty {
            Section("Servers") {
                for server in state.servers {
                    key(server.id) {
                        ContextMenu(items: [MenuItem("Remove", systemImage: "trash", role: .destructive) { send(.removeClicked(server)) }]) {
                            ListRow(title: server.title, systemImage: "server.rack", showsChevron: true, onClick: { send(.serverClicked(server)) })
                        }
                    }
                }
            }
        }
    }
}
