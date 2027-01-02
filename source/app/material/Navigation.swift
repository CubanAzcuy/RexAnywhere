import CoreUI
import FeatureServersApi
import FeatureSessionsApi
import SwiftMultiplatform
import SwiftMultiplatformMaterial3
import SwiftMultiplatformNavigation
import SwiftMultiplatformNavigationUI
import SwiftMultiplatformRuntime

/// Navigation 3's display, with transitions like the system's between activities. From 840 wide the sessions are a narrow list with the
/// open terminal beside them.
@Composable
func AppNavigation(_ backStack: NavBackStack, decorators: [any NavEntryDecorator], entry: @escaping (AnyNavKey) -> NavEntry) {
    // The servers take the whole window. A terminal that was open beside the list would stay on top of them, so it is put away.
    let keys = backStack.keys
    if let last = keys.last, last.as(Servers.self) == nil, keys.contains(where: { $0.as(Servers.self) != nil }) {
        LaunchedEffect(keys.count) { _ in backStack.setKeys(keys.filter { $0.as(Sessions.self) != nil || $0.as(Servers.self) != nil }) }
    }
    NavDisplay(backStack: backStack, modifier: Modifier.empty.fillMaxSize(), onBack: { backStack.pop() }, entryDecorators: decorators,
               sceneStrategies: [ColumnsSceneStrategy(), SinglePaneSceneStrategy()], transitionSpec: { _ in openPage }, popTransitionSpec: { _ in back(1) },
               // The page goes away from the edge the finger came from.
               predictivePopTransitionSpec: { _, edge in back(edge == BackEventCompat.EDGE_RIGHT ? -1 : 1) }, entryProvider: entry)
}

private let duration = 350

/// The sessions beside what is opened from them. A page that is neither, as the servers over the sessions, takes the whole window.
private struct ColumnsSceneStrategy: SceneStrategy {
    func calculateScene(entries: [NavEntry], context: SceneStrategyContext) -> (any Scene)? {
        guard context.availableWidth >= 840, let list = entries.first, list.paneRole == .sidebar,
              entries.dropFirst().allSatisfy({ $0.paneRole == .detail }) else { return nil }
        return ColumnsScene(list: list, details: Array(entries.dropFirst()))
    }
}

private struct ColumnsScene: Scene {
    let entries: [NavEntry]
    /// What back leaves: the same list with what was under the page on top.
    let previousEntries: [NavEntry]
    let content: () -> Void
    /// One for whatever is beside the list, so that choosing another terminal is not a new page.
    var key: String { "ColumnsScene" }

    init(list: NavEntry, details: [NavEntry]) {
        let detail = details.last
        entries = [list] + (detail.map { [$0] } ?? [])
        previousEntries = detail == nil ? [] : [list] + details.dropLast()
        content = { Columns(list, detail) }
    }
}

/// The list about 320 wide and the terminal in the rest, both under a strip as dark as the terminal, where the system's clock is light.
@Composable
private func Columns(_ list: NavEntry, _ detail: NavEntry?) {
    DarkPageBars()
    Box(Modifier.empty.fillMaxSize().background(Color(0xFF000000 | materialTerminalBackground)).statusBarsPadding()) {
        Row(Modifier.empty.fillMaxSize()) {
            Box(Modifier.empty.width(320).fillMaxHeight()) {
                CompositionLocalProvider(LocalOpenTerminalId.provides(openTerminalId(detail?.key)), LocalInColumns.provides(true)) { list.content() }
            }
            // The same edge under either appearance: the list may be light, the terminal is always dark.
            VerticalDivider(color: Color(0xFF3A3F4B))
            Box(Modifier.empty.weight(1).fillMaxHeight()) {
                key(detail?.contentKey ?? "") {
                    CompositionLocalProvider(LocalInColumns.provides(true)) {
                        if let detail { detail.content() } else { NothingOpen() }
                    }
                }
            }
        }
    }
}

@Composable
private func NothingOpen() {
    Box(Modifier.empty.fillMaxSize(), contentAlignment: .center) {
        Text("Choose a terminal", size: 16, color: Color(0xFFA9AFBC))
    }
}

/// The new page slides in over the old one, which moves a little.
private var openPage: ContentTransform {
    let slide = AnimationSpec.tween(durationMillis: duration, easing: Easing(0.05, 0.7, 0.1, 1))         // Material's emphasized decelerate
    return ContentTransform(targetContentEnter: slideInHorizontally(animationSpec: slide) { $0 * 0.25 } + fadeIn(animationSpec: .tween(durationMillis: 120)),
                            initialContentExit: slideOutHorizontally(animationSpec: slide) { -$0 * 0.08 })
}

/// The page gets smaller and moves aside over the one before it, which stands still and gets brighter.
private func back(_ side: CGFloat) -> ContentTransform {
    let follow = AnimationSpec.tween(durationMillis: duration, easing: Easing(0.1, 0.1, 0, 1))
    return ContentTransform(targetContentEnter: fadeIn(animationSpec: .tween(durationMillis: duration, easing: LinearEasing), initialAlpha: 0.5),
                            initialContentExit: scaleOut(animationSpec: follow, targetScale: 0.85) + slideOutHorizontally(animationSpec: follow) { $0 * 0.1 * side }
                                + fadeOut(animationSpec: .tween(durationMillis: duration * 4 / 10, delayMillis: duration * 6 / 10, easing: LinearEasing)))
}
