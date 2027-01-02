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
public func RexAnywhereTerminal(
    _ wiring: TerminalWiring,
    modifier: Modifier = .empty
) {
    let terminal = LocalTerminal.current
    let backStack = remember {
        NavBackStack(initial: [
            wiring.servers.current == nil ? AnyNavKey(Servers()) : AnyNavKey(Sessions())
        ])
    }
    let retained = remember { RetainedEntries() }
    let keys = backStack.keys
    SideEffect { retained.keep(keys) }
    AttachToTerminal(wiring, retained)

    let lists = keys.filter { !isDetail($0) }
    let list = lists.last ?? AnyNavKey(Servers())
    let showsServers = list.as(Servers.self) != nil
    let detail = showsServers ? nil : keys.last(where: isDetail)
    let form = WindowForm(columns: terminal.columns)
    let focus = wiring.focus
    let side = shownSide(focus, hasDetail: detail != nil)

    CompositionLocalProvider(
        LocalNotices.provides(wiring.notices),
        LocalPanelFocus.provides(focus),
        LocalOwnTerminalId.provides(wiring.ownTerminalId),
        LocalReadOnly.provides(wiring.readOnly)
    ) {
        Column(modifier.fillMaxSize()) {
            QuitsOnSecondEscape()
            let panes = TerminalPanes(
                wiring: wiring,
                backStack: backStack,
                list: list,
                canLeaveList: lists.count > 1,
                detail: detail,
                retained: retained
            )
            if showsServers || (form == .narrow && side == .list) {
                Box(
                    Modifier
                        .weight(1)
                        .fillMaxWidth()
                ) { ListPane(panes) }
            } else if form == .narrow, let detail {
                Box(
                    Modifier
                        .weight(1)
                        .fillMaxWidth()
                ) {
                    Entry(wiring, backStack, detail, canLeave: true, detail: detail, retained)
                }
            } else {
                BothPanes(panes, Modifier.weight(1))
            }
            StatusLine(keys: wiring.readOnly ? "read only · ^C quit" : "^C quit")
        }
    }
}

/// What a presenter says or copies is shown as a line; what the screens keep goes with the app.
@Composable
private func AttachToTerminal(_ wiring: TerminalWiring, _ retained: RetainedEntries) {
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
}

/// Which side has the keys; with nothing beside the list, the list has them.
@Composable
private func shownSide(_ focus: PanelFocus, hasDetail: Bool) -> PanelFocus.Side {
    if !hasDetail, focus.side == .detail { SideEffect { focus.toList() } }
    return hasDetail ? focus.side : .list
}

/// What the two sides are drawn from.
private struct TerminalPanes {
    var wiring: TerminalWiring
    var backStack: NavBackStack
    var list: AnyNavKey
    var canLeaveList: Bool
    var detail: AnyNavKey?
    var retained: RetainedEntries
}

@Composable
private func ListPane(_ panes: TerminalPanes) {
    Entry(
        panes.wiring,
        panes.backStack,
        panes.list,
        canLeave: panes.canLeaveList,
        detail: panes.detail,
        panes.retained
    )
}

/// The list on the left and what is open beside it.
@Composable
private func BothPanes(_ panes: TerminalPanes, _ modifier: Modifier = .empty) {
    Row(modifier.fillMaxWidth()) {
        Box(
            Modifier
                .width(listColumns)
                .fillMaxHeight()
        ) { ListPane(panes) }
        Box(
            Modifier
                .weight(1)
                .fillMaxHeight()
        ) {
            if let detail = panes.detail {
                Entry(
                    panes.wiring,
                    panes.backStack,
                    detail,
                    canLeave: true,
                    detail: detail,
                    panes.retained
                )
            } else {
                NothingOpen()
            }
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
