import Foundation
import SwiftMultiplatform
import SwiftMultiplatformRuntime

/// A page's ground up to the screen's edges. Only a `List` tells the navigation what is behind the status bar; a page of our own lies below
/// it, so it paints past its own top and bottom.
@Composable
public func PageGround(_ color: Color) {
    Box(Modifier.empty.fillMaxSize().drawBehind { scope in
        scope.drawRect(color, topLeft: CGPoint(x: 0, y: -200), size: CGSize(width: scope.size.width, height: scope.size.height + 400))
    }) {}
}

/// A pushed page keeps the room of the navigation bar even when the bar is hidden (the library's `NavigationStack`), which leaves a gap
/// above a bar of our own. This measures the gap under the status bar and takes it back. On the Mac the page is left as it is.
@Composable
public func FillHiddenBar(_ content: @escaping () -> Void) {
    #if targetEnvironment(macCatalyst)
    content()
    #else
    let gap = remember { mutableStateOf(CGFloat(0)) }
    let status = WindowInsets.statusBars.top
    let taken = gap.value
    Box(Modifier.empty.fillMaxSize().onGloballyPositioned { gap.value = max(0, $0.positionInRoot.y - status) }) {
        Box(Modifier.empty.fillMaxSize().layout { measurable, constraints in
            let placeable = measurable.measure(Constraints(minW: constraints.maxW, maxW: constraints.maxW, minH: constraints.maxH + taken,
                                                           maxH: constraints.maxH + taken))
            return layout(constraints.maxW, constraints.maxH) { _ in placeable.place(x: 0, y: -taken) }
        }) { content() }
    }
    #endif
}
