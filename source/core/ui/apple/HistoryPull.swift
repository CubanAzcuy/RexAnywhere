import Foundation
import SwiftMultiplatform

/// Hears a drag or the wheel pull on past the top of the terminal's list, which asks for what is above it. A fling's rest does not count.
final class HistoryPull: NestedScrollConnection {
    var notches = Notches()
    var pulled: (() -> Void)?

    func onPostScroll(consumed: CGPoint, available: CGPoint, source: NestedScrollSource) -> CGPoint {
        guard let pulled, source == .userInput, available.y > 0 else { return .zero }
        // A line's worth of travel, so that a touch that only rests at the top asks for nothing.
        if notches.pull(Double(available.y)) != 0 { pulled() }
        return CGPoint(x: 0, y: available.y)
    }
}
