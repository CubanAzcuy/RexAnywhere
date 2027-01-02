import CorePresenter
import CoreUI
import DataRexApi
import DataServersApi
import SwiftMultiplatform
import SwiftMultiplatformMaterial3
import SwiftMultiplatformRuntime

/// Android and Linux: Material 3. What this is for, the field with its button, and the known servers on a card.
@Composable
func ServersScreen(_ screen: Screen<ServersState, ServersEvent>) {
    let state = screen.state, send = screen.eventSink
    let keyboard = LocalSoftwareKeyboardController.current
    let colors = MaterialThemeValues.colorScheme
    let address = rememberTyped(state.address) { send(.addressChanged($0)) }
    let user = rememberTyped(state.user) { send(.userChanged($0)) }
    let password = rememberTyped(state.password) { send(.passwordChanged($0)) }
    let connect = {
        keyboard?.hide(); send(.connectClicked)
    }
    Scaffold(topBar: { AppTopBar("Rex Servers") }) { bars in
        Column(
            Modifier.empty
                .fillMaxSize()
                .padding(bars)
                .imePadding()
                .verticalScroll(rememberScrollState())
                .wrapContentWidth()
                .widthIn(max: 640)
                .padding(start: 16, top: 4, end: 16, bottom: 24),
            verticalArrangement: .spacedBy(16)
        ) {
            Text(
                "Connect to a Rex server. Enter its address, such as one on your tailnet.",
                modifier: Modifier.empty.padding(horizontal: 4),
                size: 16,
                color: colors.onSurfaceVariant,
                lineHeight: .sp(23)
            )
            TextField(
                value: address.text,
                onValueChange: { address.type($0) },
                modifier: Modifier.empty.fillMaxWidth(),
                label: { Text("Server address") },
                placeholder: {
                    Text("https://rex.my-tailnet.ts.net", overflow: .ellipsis, maxLines: 1)
                },
                isError: !state.problem.isEmpty,
                keyboardOptions: KeyboardOptions(
                    capitalization: .none,
                    autoCorrectEnabled: false,
                    keyboardType: .uri,
                    imeAction: .go
                ),
                keyboardActions: KeyboardActions(onGo: connect),
                singleLine: true,
                shape: .rounded(16),
                colors: TextFieldDefaults.colors(
                    focusedContainerColor: colors.surfaceContainer,
                    unfocusedContainerColor: colors.surfaceContainer,
                    errorContainerColor: colors.surfaceContainer,
                    focusedIndicatorColor: .clear,
                    unfocusedIndicatorColor: .clear,
                    errorIndicatorColor: .clear
                )
            )
            // A proxy in front of the server may ask for these. Fields of their own: typed into the address they need `@` and `%2F`.
            SignInField("User name (optional)", user, isPassword: false, connect)
            SignInField("Password", password, isPassword: true, connect)
            if !state.problem.isEmpty {
                Text(
                    state.problem,
                    modifier: Modifier.empty.padding(horizontal: 4),
                    size: 14,
                    color: colors.error,
                    lineHeight: .sp(20)
                )
            }
            WideButton("Connect", enabled: !address.text.isEmpty, onClick: connect)
            GroupCard(Modifier.empty.padding(top: 8)) {
                NotifyRow(state.notifies, isBlocked: state.notificationsOff, send)
            }
            if !state.servers.isEmpty {
                Column(
                    Modifier.empty
                        .fillMaxWidth()
                        .padding(top: 8),
                    verticalArrangement: .spacedBy(8)
                ) {
                    SectionHeading("Saved servers", Modifier.empty.padding(start: 16))
                    GroupCard {
                        for (index, server) in state.servers.enumerated() {
                            key(server.id) {
                                if index > 0 {
                                    HorizontalDivider(
                                        Modifier.empty.padding(start: 64),
                                        color: MaterialThemeValues.colorScheme.outlineVariant
                                    )
                                }
                                ServerRow(server, failure: failure(of: server, state.link), send)
                            }
                        }
                    }
                    Text(
                        "Touch and hold a server to change or remove it.",
                        modifier: Modifier.empty.padding(start: 16),
                        size: 13,
                        color: colors.onSurfaceVariant
                    )
                }
            }
        }
    }
}

/// Why the link to this server failed; empty for any other.
private func failure(of server: SavedServer, _ link: RexLink) -> String {
    if case .failed(server.address, let reason) = link { reason } else { "" }
}

@Composable
private func NotifyRow(_ isOn: Bool, isBlocked: Bool, _ send: EventSink<ServersEvent>) {
    let colors = MaterialThemeValues.colorScheme
    Row(
        Modifier.empty
            .fillMaxWidth()
            .clickable { send(.notifiesChanged(!isOn)) }
            .heightIn(min: 64)
            .padding(start: 16, top: 10, end: 16, bottom: 10),
        horizontalArrangement: .spacedBy(12),
        verticalAlignment: .center
    ) {
        Column(Modifier.empty.weight(1)) {
            Text("Notify when a terminal waits", size: 16)
            Text("Stays connected in the background", size: 13, color: colors.onSurfaceVariant)
            if isBlocked {
                Text(
                    "Notifications are off for RexAnywhere in system settings",
                    size: 13,
                    color: colors.error,
                    lineHeight: .sp(18)
                )
            }
        }
        Switch(checked: isOn, onCheckedChange: { send(.notifiesChanged($0)) })
    }
}

@Composable
private func SignInField(
    _ label: String,
    _ typed: TypedText,
    isPassword: Bool,
    _ connect: @escaping () -> Void
) {
    let colors = MaterialThemeValues.colorScheme
    TextField(
        value: typed.text,
        onValueChange: { typed.type($0) },
        modifier: Modifier.empty.fillMaxWidth(),
        label: { Text(label) },
        visualTransformation: isPassword ? PasswordVisualTransformation() : nil,
        keyboardOptions: KeyboardOptions(
            capitalization: .none,
            autoCorrectEnabled: false,
            keyboardType: isPassword ? .password : .ascii,
            imeAction: .go
        ),
        keyboardActions: KeyboardActions(onGo: connect),
        singleLine: true,
        shape: .rounded(16),
        colors: TextFieldDefaults.colors(
            focusedContainerColor: colors.surfaceContainer,
            unfocusedContainerColor: colors.surfaceContainer,
            focusedIndicatorColor: .clear,
            unfocusedIndicatorColor: .clear
        )
    )
}

@Composable
private func ServerRow(_ server: SavedServer, failure: String, _ send: EventSink<ServersEvent>) {
    let open = remember { mutableStateOf(false) }
    let colors = MaterialThemeValues.colorScheme
    Box {
        Row(
            Modifier.empty
                .fillMaxWidth()
                .combinedClickable(onLongClick: { open.value = true }) {
                    send(.serverClicked(server))
                }
                .heightIn(min: 64)
                .padding(start: 12, top: 10, end: 10, bottom: 10),
            verticalAlignment: .center
        ) {
            Box(
                Modifier.empty
                    .size(36)
                    .background(colors.primaryContainer, shape: .rounded(10)),
                contentAlignment: .center
            ) {
                Icon(
                    imageVector: serverIcon,
                    contentDescription: nil,
                    modifier: Modifier.empty.size(22),
                    tint: colors.onPrimaryContainer
                )
            }
            Column(
                Modifier.empty
                    .weight(1)
                    .padding(start: 12)
            ) {
                Text(server.title, size: 16, overflow: .ellipsis, maxLines: 2)
                // The whole address below: two servers of one machine differ only there.
                Text(
                    server.shown,
                    size: 13,
                    color: colors.onSurfaceVariant,
                    overflow: .middleEllipsis,
                    softWrap: false,
                    maxLines: 1
                )
                if !failure.isEmpty {
                    Text(failure, size: 13, color: colors.error, lineHeight: .sp(18))
                }
            }
            Icon(imageVector: chevronIcon, contentDescription: nil, tint: colors.onSurfaceVariant)
        }
        DropdownMenu(expanded: open.value, onDismissRequest: { open.value = false }) {
            DropdownMenuItem(
                text: { Text("Edit", size: 16) },
                onClick: {
                    open.value = false; send(.editClicked(server))
                }
            )
            DropdownMenuItem(
                text: { Text("Remove", size: 16, color: MaterialThemeValues.colorScheme.error) },
                onClick: {
                    open.value = false; send(.removeClicked(server))
                }
            )
        }
    }
}
