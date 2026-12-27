import SwiftMultiplatformNavigation

/// The app's navigator, over the Navigation 3 back stack; each screen gets its own. Screens never touch the back stack.
/// A detail screen is always the last and the only one of its kind, so that a wide window can show it beside the rest.
public final class BackStackNavigator: Navigator {
    private let backStack: NavBackStack
    private let screen: AnyNavKey
    private let hasTwoColumns: Bool
    private let isDetail: (AnyNavKey) -> Bool

    private let isOnTop: (AnyNavKey) -> Bool

    /// `isOnTop` names the details that open over the one there is, so that back returns to it.
    public init(_ backStack: NavBackStack, screen: AnyNavKey, hasTwoColumns: Bool, isDetail: @escaping (AnyNavKey) -> Bool,
                isOnTop: @escaping (AnyNavKey) -> Bool = { _ in false }) {
        self.isOnTop = isOnTop
        self.backStack = backStack
        self.screen = screen
        self.hasTwoColumns = hasTwoColumns
        self.isDetail = isDetail
    }

    public func push(_ destination: any NavKey) {
        let destination = AnyNavKey(destination), lists = backStack.keys.filter { !isDetail($0) }, details = backStack.keys.filter(isDetail)
        if isOnTop(destination) {
            if !backStack.keys.contains(destination) { backStack.setKeys(backStack.keys + [destination]) }
        } else if isDetail(destination) {
            backStack.setKeys(lists + [destination])
        } else if !lists.contains(destination) {
            backStack.setKeys(lists + [destination] + details)
        }
    }

    public func showBeside(_ destination: any NavKey) { if hasTwoColumns { push(destination) } }
    public func goTo(_ root: any NavKey, above: [any NavKey]) { backStack.setKeys(([root] + above).map { AnyNavKey($0) }) }
    /// Takes this screen away, also when the details of a movie are open beside it.
    public func back() { if screen != backStack.keys.first { backStack.setKeys(backStack.keys.filter { $0 != screen }) } }
}
