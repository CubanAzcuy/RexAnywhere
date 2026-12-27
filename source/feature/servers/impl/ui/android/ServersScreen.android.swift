import CorePresenter
import CoreUI
import DataServersApi
import SwiftMultiplatform
import SwiftMultiplatformRuntime

/// Android: Material 3. The field first, the known servers below it.
@Composable
func ServersScreen(_ screen: Screen<ServersState, ServersEvent>) {
    let state = screen.state, send = screen.eventSink
    let keyboard = LocalSoftwareKeyboardController.current
    let connect = { keyboard?.hide(); send(.connectClicked) }
    Scaffold(topBar: { AppTopBar("Rex servers") }) { bars in
        Column(Modifier.empty.fillMaxSize().padding(bars).verticalScroll(rememberScrollState())) {
            Column(Modifier.empty.fillMaxWidth().padding(16), verticalArrangement: .spacedBy(12)) {
                OutlinedTextField(value: state.address, onValueChange: { send(.addressChanged($0)) }, modifier: Modifier.empty.fillMaxWidth(),
                                  label: { Text("Server address") }, placeholder: { Text("https://rex.my-tailnet.ts.net") },
                                  supportingText: { Text(state.problem.isEmpty ? "A Rex server you can reach, such as one on your tailnet." : state.problem) },
                                  isError: !state.problem.isEmpty,
                                  keyboardOptions: KeyboardOptions(capitalization: .none, autoCorrectEnabled: false, keyboardType: .uri, imeAction: .go),
                                  keyboardActions: KeyboardActions(onGo: connect), singleLine: true)
                Button(onClick: connect, enabled: !state.address.isEmpty) { Text("Connect") }
            }
            for server in state.servers {
                key(server.id) {
                    ListItem(onClick: { send(.serverClicked(server)) }, trailingContent: { TextButton(onClick: { send(.removeClicked(server)) }) { Text("Remove") } }) {
                        Text(server.title, overflow: .ellipsis, maxLines: 1)
                    }
                }
            }
        }
    }
}
