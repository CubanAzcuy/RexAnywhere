import Foundation
import SwiftMultiplatform

/// Hears what a drag or the wheel leaves over at an end of the terminal's text and tells the program, which has the history. A fling's rest
/// is not passed on, so nothing goes on scrolling once the finger lifts.
final class HistoryPull: NestedScrollConnection {
    var notches = Notches()
    /// Nil while the history is the app's own.
    var send: ((Int) -> Void)?

    func onPostScroll(consumed: CGPoint, available: CGPoint, source: NestedScrollSource) -> CGPoint {
        guard let send, source == .userInput, available.y != 0 else { return .zero }
        let lines = notches.pull(Double(available.y))
        if lines != 0 { send(lines) }
        return CGPoint(x: 0, y: available.y)
    }
}
