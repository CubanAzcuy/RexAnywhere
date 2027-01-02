import CorePresenter
import CoreUI
import DataRexApi
import DataServersApi
import Foundation
import SwiftMultiplatform
import SwiftMultiplatformCupertino
import SwiftMultiplatformRuntime

/// iPhone, iPad and Mac: how to connect, the address, a large button, and the servers used before.
@Composable
func ServersScreen(_ screen: Screen<ServersState, ServersEvent>) {
    let state = screen.state, send = screen.eventSink
    let colors = LocalColorScheme.current
    #if targetEnvironment(macCatalyst)
        let column = LocalAppColumn.current
    #endif
    NavigationTitle("Rex Servers", displayMode: .inline)
    #if DEBUG
        DebugEdit(state, send)
    #endif
    GroupedPage {
        #if targetEnvironment(macCatalyst)
            // The narrow list's bar has no room for the title.
            if column == .list {
                Text(
                    "Rex Servers",
                    modifier: Modifier.empty
                        .fillMaxWidth()
                        .padding(horizontal: 4),
                    size: 14,
                    fontWeight: .semiBold,
                    color: colors.label
                )
            }
        #endif
        Text(
            "Connect to a Rex server. Enter its address, such as one on your tailnet.",
            modifier: Modifier.empty
                .fillMaxWidth()
                .padding(horizontal: 12),
            size: GroupedSize.text,
            color: colors.secondaryLabel,
            textAlign: .center
        )
        AddressCard(state, send)
        WideButton("Connect", isEnabled: !state.address.isEmpty) { send(.connectClicked) }
        if !state.servers.isEmpty {
            CardGroup("Saved servers") {
                for (index, server) in state.servers.enumerated() {
                    key(server.id) {
                        if index > 0 { Hairline(inset: GroupedSize.rowIcon + 28) }
                        ServerRow(server, problem: linkProblem(of: server, state.link), send)
                    }
                }
            }
        }
        Card { NotifyRow(state.notifies, isBlocked: state.notificationsOff, send) }
    }
}

/// The setting for the alerts. On Apple they come while the app runs.
@Composable
private func NotifyRow(_ isOn: Bool, isBlocked: Bool, _ send: EventSink<ServersEvent>) {
    Row(
        Modifier.empty
            .fillMaxWidth()
            .heightIn(min: GroupedSize.row)
            .padding(horizontal: 16, vertical: 8),
        horizontalArrangement: .spacedBy(12),
        verticalAlignment: .center
    ) {
        Column(Modifier.empty.weight(1), verticalArrangement: .spacedBy(2)) {
            Text(
                "Notify when a terminal waits",
                size: GroupedSize.text + 1,
                color: LocalColorScheme.current.label
            )
            if isBlocked {
                Text(
                    notificationsOffText,
                    size: GroupedSize.text - 2,
                    color: LocalColorScheme.current.orange
                )
            }
        }
        Switch(checked: isOn, onCheckedChange: { send(.notifiesChanged($0)) })
    }
}

#if targetEnvironment(macCatalyst)
    private let notificationsOffText = "Notifications are off for RexAnywhere in System Settings"
#else
    private let notificationsOffText = "Notifications are off for RexAnywhere in Settings"
#endif

@Composable
private func AddressCard(_ state: ServersState, _ send: EventSink<ServersEvent>) {
    let colors = LocalColorScheme.current
    Column(Modifier.empty.fillMaxWidth(), verticalArrangement: .spacedBy(8)) {
        Card {
            CardField(
                "https://rex.my-tailnet.ts.net",
                text: state.address,
                keyboardOptions: KeyboardOptions(
                    capitalization: .none,
                    autoCorrectEnabled: false,
                    keyboardType: .uri,
                    imeAction: .go
                ),
                onChange: { send(.addressChanged($0)) },
                onGo: { send(.connectClicked) }
            )
        }
        // A proxy in front of the server may ask for these. Fields of their own: typed into the address they need `@` and `%2F`.
        Card {
            Column(Modifier.empty.fillMaxWidth()) {
                CardField(
                    "User name (optional)",
                    text: state.user,
                    keyboardOptions: KeyboardOptions(
                        capitalization: .none,
                        autoCorrectEnabled: false,
                        keyboardType: .ascii,
                        imeAction: .go
                    ),
                    onChange: { send(.userChanged($0)) },
                    onGo: { send(.connectClicked) }
                )
                Box(
                    Modifier.empty
                        .fillMaxWidth()
                        .heightIn(min: GroupedSize.field)
                        .padding(horizontal: 16, vertical: (GroupedSize.field - 24) / 2),
                    contentAlignment: .centerStart
                ) {
                    SecureField(
                        "Password",
                        text: Binding(get: { state.password }, set: { send(.passwordChanged($0)) }),
                        style: .plain,
                        modifier: Modifier.empty.fillMaxWidth(),
                        keyboardActions: KeyboardActions(onGo: { send(.connectClicked) })
                    )
                }
            }
        }
        if !state.problem.isEmpty {
            Text(
                state.problem,
                modifier: Modifier.empty.padding(horizontal: 16),
                size: 14,
                color: colors.red
            )
        }
    }
}

/// Why the server in use can't be reached; empty for the others and while all is well.
private func linkProblem(of server: SavedServer, _ link: RexLink) -> String {
    if case .failed(let address, let reason) = link, address == server.address {
        reason
    } else {
        ""
    }
}

@Composable
private func ServerRow(_ server: SavedServer, problem: String, _ send: EventSink<ServersEvent>) {
    let colors = LocalColorScheme.current
    let items = [
        MenuItem("Edit", systemImage: "pencil") { send(.editClicked(server)) },
        MenuItem("Remove", systemImage: "trash", role: .destructive) {
            send(.removeClicked(server))
        }
    ]
    SwipeActions(trailing: [
        SwipeAction("Remove", systemImage: "trash", role: .destructive) {
            send(.removeClicked(server))
        }
    ]) {
        ContextMenu(items: items) {
            Row(
                Modifier.empty
                    .fillMaxWidth()
                    .heightIn(min: GroupedSize.row)
                    .background(colors.secondaryGroupedBackground)
                    .clickable(role: .button) { send(.serverClicked(server)) }
                    .padding(horizontal: 16, vertical: 8),
                horizontalArrangement: .spacedBy(12),
                verticalAlignment: .center
            ) {
                Box(
                    Modifier.empty
                        .size(GroupedSize.rowIcon)
                        .background(colors.tint, shape: .continuous(GroupedSize.rowIcon / 4)),
                    contentAlignment: .center
                ) {
                    Icon(
                        systemName: "server.rack",
                        contentDescription: nil,
                        pointSize: GroupedSize.rowIcon / 2,
                        weight: .semibold,
                        tint: .white
                    )
                }
                Column(Modifier.empty.weight(1), verticalArrangement: .spacedBy(2)) {
                    Text(
                        server.title,
                        size: GroupedSize.text + 1,
                        color: colors.label,
                        overflow: .ellipsis,
                        softWrap: false,
                        maxLines: 1
                    )
                    // The whole address below: two servers of one machine differ only there.
                    Text(
                        server.shown,
                        size: GroupedSize.text - 2,
                        color: colors.secondaryLabel,
                        overflow: .middleEllipsis,
                        softWrap: false,
                        maxLines: 1
                    )
                    if !problem.isEmpty {
                        Text(problem, size: GroupedSize.text - 2, color: colors.orange)
                    }
                }
                Icon(
                    systemName: "chevron.right",
                    contentDescription: nil,
                    pointSize: 13,
                    weight: .semibold,
                    tint: colors.tertiaryLabel
                )
            }
        }
    }
}

#if DEBUG
    /// For a check without touching: `REX_EDIT=1` chooses Edit for the last saved server.
    @Composable
    private func DebugEdit(_ state: ServersState, _ send: EventSink<ServersEvent>) {
        LaunchedEffect(state.servers.last?.id) { _ in
            if ProcessInfo.processInfo.environment["REX_EDIT"] != nil,
                let server = state.servers.last
            {
                send(.editClicked(server))
            }
        }
    }
#endif
