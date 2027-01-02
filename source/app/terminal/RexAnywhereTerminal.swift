import CoreNavigation
import CoreTerminalUI
import FeatureServersApi
import FeatureSessionsApi
import SwiftMultiplatformNavigation
import SwiftMultiplatformRuntime
import SwiftMultiplatformTerminal

/// How wide the tree is beside a terminal's text.
private let listColumns = 40

/// The whole app in a terminal: the list on top of the back stack on the left and what is open beside it on the right, or one
/// of the two in a narrow window. The back stack and its rules are the app's own (`BackStackNavigator`).
@Composable
public func RexAnywhereTerminal(_ wiring: TerminalWiring) {
    let terminal = LocalTerminal.current
    let backStack = remember {
        NavBackStack(initial: [
            wiring.servers.current == nil ? AnyNavKey(Servers()) : AnyNavKey(Sessions())
        ])
    }
    let retained = remember { RetainedEntries() }
    let keys = backStack.keys
    SideEffect { retained.keep(keys) }
    DisposableEffect(0) {
        // What a presenter says in passing is the line at the bottom; a terminal has no clipboard of its own to copy to.
        let stopToasts = wiring.toaster.attach { wiring.notices.show($0) }
        let stopCopies = wiring.copier.attach { _, _ in
            wiring.notices.show("Copying is not in the terminal yet.")
        }
        return {
            stopToasts(); stopCopies(); retained.clear()
        }
    }

    let lists = keys.filter { !isDetail($0) }
    let list = lists.last ?? AnyNavKey(Servers())
    let showsServers = list.as(Servers.self) != nil
    let detail = showsServers ? nil : keys.last(where: isDetail)
    let form = WindowForm(columns: terminal.columns)
    let focus = wiring.focus
    // With nothing beside the list, the list has the keys.
    if detail == nil, focus.side == .detail { SideEffect { focus.toList() } }
    let side = detail == nil ? PanelFocus.Side.list : focus.side

    CompositionLocalProvider(
        LocalNotices.provides(wiring.notices),
        LocalPanelFocus.provides(focus),
        LocalOwnTerminalId.provides(wiring.ownTerminalId),
        LocalReadOnly.provides(wiring.readOnly)
    ) {
        Column(Modifier.fillMaxSize()) {
            QuitsOnSecondEscape()
            if showsServers || (form == .narrow && side == .list) {
                Box(
                    Modifier
                        .weight(1)
                        .fillMaxWidth()
                ) {
                    Entry(
                        wiring,
                        backStack,
                        list,
                        canLeave: lists.count > 1,
                        detail: detail,
                        retained
                    )
                }
            } else if form == .narrow, let detail {
                Box(
                    Modifier
                        .weight(1)
                        .fillMaxWidth()
                ) { Entry(wiring, backStack, detail, canLeave: true, detail: detail, retained) }
            } else {
                Row(
                    Modifier
                        .weight(1)
                        .fillMaxWidth()
                ) {
                    Box(
                        Modifier
                            .width(listColumns)
                            .fillMaxHeight()
                    ) {
                        Entry(
                            wiring,
                            backStack,
                            list,
                            canLeave: lists.count > 1,
                            detail: detail,
                            retained
                        )
                    }
                    Box(
                        Modifier
                            .weight(1)
                            .fillMaxHeight()
                    ) {
                        if let detail {
                            Entry(
                                wiring,
                                backStack,
                                detail,
                                canLeave: true,
                                detail: detail,
                                retained
                            )
                        } else {
                            NothingOpen()
                        }
                    }
                }
            }
            StatusLine(keys: wiring.readOnly ? "read only · ^C quit" : "^C quit")
        }
    }
}

/// One screen of the back stack, with what it keeps while it is there and a navigator of its own.
@Composable
private func Entry(
    _ wiring: TerminalWiring,
    _ backStack: NavBackStack,
    _ entry: AnyNavKey,
    canLeave: Bool,
    detail: AnyNavKey?,
    _ retained: RetainedEntries
) {
    key(entry) {
        let navigator = remember {
            BackStackNavigator(backStack, screen: entry, hasTwoColumns: true, isDetail: isDetail)
        }
        CompositionLocalProvider(LocalViewModelStoreOwner.provides(retained.owner(for: entry))) {
            TerminalEntry(
                wiring,
                key: entry,
                navigator: navigator,
                canLeave: canLeave,
                detail: detail
            )
        }
    }
}

/// The right side while no terminal is open.
@Composable
private func NothingOpen() {
    Panel(modifier: Modifier.fillMaxSize()) { Text("Select a terminal to read it.", style: .dim) }
}
