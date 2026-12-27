import FeatureNewTerminalApi
import FeaturePaneApi
import FeatureServersApi
import FeatureSessionsApi
import Foundation
import SwiftMultiplatform
import SwiftMultiplatformNavigation
import SwiftMultiplatformNavigationUI
import SwiftMultiplatformRuntime

#if targetEnvironment(macCatalyst)
let rexPlatformName = "macos"
#else
let rexPlatformName = "ios"
#endif

/// Started from a terminal of Rex, the app finds that server in `REX_SERVER`, which Rex sets in each of its terminals.
func rexServerOfThisComputer() -> String? { ProcessInfo.processInfo.environment["REX_SERVER"] }

/// The back stack in the system's navigation stack: its bar, back button and swipe.
@Composable
func AppNavigation(_ backStack: NavBackStack, decorators: [any NavEntryDecorator], entry: @escaping (AnyNavKey) -> NavEntry) {
    let entries = rememberDecoratedNavEntries(backStack: backStack, entryDecorators: decorators, entryProvider: entry)
    #if DEBUG
    DebugStart(backStack)
    #endif
    SystemStack(backStack, entries)
}

#if DEBUG
/// For screenshots without touching: `REX_OPEN` is `servers`, `new`, `new:<session id>` or `pane:<terminal id>`, shown once at the start.
@Composable
private func DebugStart(_ backStack: NavBackStack) {
    LaunchedEffect(true) { _ in
        let opened = debugScreen(ProcessInfo.processInfo.environment["REX_OPEN"] ?? "")
        if let opened { backStack.setKeys([AnyNavKey(Sessions()), opened]) }
    }
}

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

/// Not `@Composable`: it runs whenever `AppNavigation` does, as entries that are equal can still hold newer content.
private func SystemStack(_ backStack: NavBackStack, _ shown: [NavEntry]) {
    let path = Binding(get: { shown.dropFirst().map(\.key) }, set: { backStack.setKeys([shown[0].key] + $0) })
    NavigationStack(path: path, root: { shown[0].content() }, destination: { key in shown.first { $0.key == key }?.content() })
}
