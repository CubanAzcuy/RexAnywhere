import SwiftMultiplatformNavigation
import SwiftMultiplatformRuntime

/// What each screen on the back stack keeps while it is there (`rememberRetained`): one store for a key, emptied when the key
/// leaves the stack. Main thread only.
final class RetainedEntries {
    private var owners: [AnyNavKey: SimpleViewModelStoreOwner] = [:]

    func owner(for key: AnyNavKey) -> SimpleViewModelStoreOwner {
        if let owner = owners[key] { return owner }
        let owner = SimpleViewModelStoreOwner()
        owners[key] = owner
        return owner
    }

    /// Empties the stores of the keys that are not among `keys`.
    func keep(_ keys: [AnyNavKey]) {
        for (key, owner) in owners where !keys.contains(key) {
            owner.viewModelStore.clear()
            owners[key] = nil
        }
    }

    func clear() { keep([]) }
}
