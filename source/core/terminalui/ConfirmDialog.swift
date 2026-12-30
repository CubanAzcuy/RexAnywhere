import SwiftMultiplatformRuntime
import SwiftMultiplatformTerminal

/// A box over the screen with a question: `y` or Enter says yes, `n` or Escape no. Every key is this box's while it shows.
@Composable
public func ConfirmDialog(_ title: String, _ words: String, yes: String = "yes", onAnswer: @escaping (Bool) -> Void) {
    let keys: (KeyEvent) -> Bool = { event in
        switch event.key {
        case .enter, .character("y"), .character("Y"): onAnswer(true)
        case .escape, .character("n"), .character("N"): onAnswer(false)
        default: break
        }
        return true
    }
    Dialog(title) {
        Column(spacing: 1) {
            Text(words)
            Text("y  \(yes)    n  no", modifier: Modifier.focusedWhenShown().focusable(highlight: false).onKeyEvent(keys), style: .dim)
        }
    }
}
