import CoreUI
import FeatureNewTerminalApi
import FeaturePaneApi
import FeatureServersApi
import FeatureSessionsApi
import Foundation
import SwiftMultiplatform
import SwiftMultiplatformNavigation
import SwiftMultiplatformNavigationUI
import SwiftMultiplatformRuntime
import UIKit

#if targetEnvironment(macCatalyst)
let rexPlatformName = "macos"
#else
let rexPlatformName = "ios"
#endif

/// Started from a terminal of Rex, the app finds that server in `REX_SERVER`, which Rex sets in each of its terminals.
func rexServerOfThisComputer() -> String? { ProcessInfo.processInfo.environment["REX_SERVER"] }

/// The back stack in the system's navigation stack: its bar, back button and swipe. With room for it, the sessions are a narrow list and
/// the open terminal is beside them.
@Composable
func AppNavigation(_ backStack: NavBackStack, decorators: [any NavEntryDecorator], entry: @escaping (AnyNavKey) -> NavEntry) {
    let entries = rememberDecoratedNavEntries(backStack: backStack, entryDecorators: decorators, entryProvider: entry)
    let columns = remember { mutableStateOf(NavigationSplitViewVisibility.all) }
    #if DEBUG
    DebugStart(backStack)
    #endif
    if hasTwoColumns() {
        let lists = entries.filter { $0.paneRole != .detail }, details = entries.last { $0.paneRole == .detail }
        let show = columns.value == .detailOnly ? ShowList { columns.value = .all } : nil
        SidebarMenu(columns)
        CompositionLocalProvider(LocalOpenTerminalId.provides(details?.key.as(Pane.self)?.terminalId)) {
            Columns(columns,
                    list: {
                        CompositionLocalProvider(LocalAppColumn.provides(.list)) { SystemStack(backStack, lists, keeping: details.map { [$0.key] } ?? []) }
                    },
                    details: {
                        CompositionLocalProvider(LocalAppColumn.provides(.detail), LocalShowList.provides(show)) { Details(details) }
                    })
        }
    } else {
        SystemStack(backStack, entries)
    }
}

/// Not `@Composable`, for the reason `SystemStack` isn't.
private func Details(_ details: NavEntry?) {
    key(details?.contentKey ?? "") {
        if let details { details.content() } else {
            ContentUnavailableView("No terminal selected", systemImage: "terminal", description: "Choose one in the list, or start a new one.")
        }
    }
}

#if targetEnvironment(macCatalyst)
/// The list lies on the see-through window and can be hidden; the details are a panel on it.
private func Columns(_ shown: MutableState<NavigationSplitViewVisibility>, list: @escaping () -> Void, details: @escaping () -> Void) {
    NavigationSplitView(columnVisibility: shown, sidebarWidth: 260, style: .window, sidebar: list, detail: details)
}

@Composable
private func SidebarMenu(_ columns: MutableState<NavigationSplitViewVisibility>) {
    let isHidden = columns.value == .detailOnly
    CommandMenu("Go", items: [MenuItem(isHidden ? "Show Sidebar" : "Hide Sidebar", shortcut: KeyboardShortcut("s", modifiers: [.command, .control])) {
        columns.value = isHidden ? .all : .detailOnly
    }])
}
#else
/// iPad: both columns always show.
private func Columns(_ shown: MutableState<NavigationSplitViewVisibility>, list: @escaping () -> Void, details: @escaping () -> Void) {
    Row(Modifier.empty.fillMaxSize()) {
        Box(Modifier.empty.width(320).fillMaxHeight()) { list() }
        Divider(vertical: true)
        Box(Modifier.empty.weight(1).fillMaxHeight()) { NavigationStack(root: details) }
    }
}

@Composable
private func SidebarMenu(_ columns: MutableState<NavigationSplitViewVisibility>) {}
#endif

#if DEBUG
/// For screenshots without touching: `REX_WINDOW=500x800` holds the Mac's window at that size, and `REX_OPEN` is `servers`, `new`, `new:<session id>` or `pane:<terminal id>`, shown once at the start.
@Composable
private func DebugStart(_ backStack: NavBackStack) {
    LaunchedEffect(true) { _ in
        #if targetEnvironment(macCatalyst)
        debugWindowSize(ProcessInfo.processInfo.environment["REX_WINDOW"] ?? "")
        #endif
        let opened = debugScreen(ProcessInfo.processInfo.environment["REX_OPEN"] ?? "")
        if let opened { backStack.setKeys([AnyNavKey(Sessions()), opened]) }
    }
}

#if targetEnvironment(macCatalyst)
@MainActor
private func debugWindowSize(_ text: String) {
    let parts = text.split(separator: "x").compactMap { Double($0) }
    guard parts.count == 2 else { return }
    let size = CGSize(width: parts[0], height: parts[1])
    for case let scene as UIWindowScene in UIApplication.shared.connectedScenes {
        scene.sizeRestrictions?.minimumSize = size
        scene.sizeRestrictions?.maximumSize = size
    }
}
#endif

private func debugScreen(_ name: String) -> AnyNavKey? {
    let parts = name.split(separator: ":", maxSplits: 1).map(String.init)
    let rest = parts.count > 1 ? parts[1] : nil
    switch parts.first {
    case "servers": return AnyNavKey(Servers())
    case "new": return AnyNavKey(NewTerminal(sessionId: rest))
    case "pane": return rest.map { AnyNavKey(Pane(terminalId: $0)) }
    default: return nil
    }
}
#endif

/// `shown` in the system's navigation stack. `rest` stays on the back stack behind them: the details, which have the other column.
/// Not `@Composable`: it runs whenever `AppNavigation` does, as entries that are equal can still hold newer content.
private func SystemStack(_ backStack: NavBackStack, _ shown: [NavEntry], keeping rest: [AnyNavKey] = []) {
    let path = Binding(get: { shown.dropFirst().map(\.key) }, set: { backStack.setKeys([shown[0].key] + $0 + rest) })
    NavigationStack(path: path, root: { shown[0].content() }, destination: { key in shown.first { $0.key == key }?.content() })
}
