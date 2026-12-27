import SwiftMultiplatform
import SwiftMultiplatformNavigation
import SwiftMultiplatformNavigationUI
import SwiftMultiplatformRuntime

let rexPlatformName = "other"           // Rex has no name for Android yet

/// A phone has no Rex server of its own.
func rexServerOfThisComputer() -> String? { nil }

/// Navigation 3's display, with transitions like the system's between activities.
@Composable
func AppNavigation(_ backStack: NavBackStack, decorators: [any NavEntryDecorator], entry: @escaping (AnyNavKey) -> NavEntry) {
    NavDisplay(backStack: backStack, modifier: Modifier.empty.fillMaxSize(), onBack: { backStack.pop() }, entryDecorators: decorators,
               sceneStrategies: [SinglePaneSceneStrategy()], transitionSpec: { _ in openPage }, popTransitionSpec: { _ in back(1) },
               // The page goes away from the edge the finger came from.
               predictivePopTransitionSpec: { _, edge in back(edge == BackEventCompat.EDGE_RIGHT ? -1 : 1) }, entryProvider: entry)
}

private let duration = 350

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
