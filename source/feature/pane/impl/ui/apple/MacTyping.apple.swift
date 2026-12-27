#if targetEnvironment(macCatalyst)
import CorePresenter
import DataRexApi
import Foundation
import SwiftMultiplatform

/// A key pressed on the Mac's keyboard, for the terminal. True when it was taken. Command keys stay the app's, except ⌘V, which pastes.
/// A key held down does not repeat: Apple's systems tell of the press and the release only.
func macKeyPressed(_ event: KeyEvent, _ send: EventSink<PaneEvent>, clipboard: ClipboardManager) -> Bool {
    let isDown = event.type == .keyDown
    if event.isMetaPressed {
        guard event.key == Key.V else { return false }
        if isDown, let text = clipboard.getText(), !text.isEmpty { send(.pasted(text)) }
        return true
    }
    if let named = macNamedKey(event.key) {
        if isDown { send(.keyClicked(TerminalKey(named, ctrl: event.isCtrlPressed, alt: event.isAltPressed, shift: event.isShiftPressed))) }
        return true
    }
    if event.isCtrlPressed {
        guard let letter = event.nativeKeyEvent?.charactersIgnoringModifiers.lowercased().first else { return false }
        let key = TerminalKey(letter, alt: event.isAltPressed)
        guard key.event != nil else { return false }
        if isDown { send(.keyClicked(key)) }
        return true
    }
    // What the layout made of the key, which leaves out the private signs UIKit has for keys that type nothing.
    let text = String(String.UnicodeScalarView(event.characters.unicodeScalars.filter { $0.value >= 0x20 && $0.value != 0x7F && !(0xF700 ... 0xF8FF).contains($0.value) }))
    guard !text.isEmpty, !text.hasPrefix("UIKeyInput") else { return false }
    if isDown { send(.typed(text)) }
    return true
}

private func macNamedKey(_ key: Key) -> TerminalKey.Named? {
    switch key {
    case Key.Enter, Key.NumPadEnter: .enter
    case Key.Escape: .escape
    case Key.Tab: .tab
    case Key.Backspace: .backspace
    case Key.Delete: .delete
    case Key.DirectionUp: .up
    case Key.DirectionDown: .down
    case Key.DirectionLeft: .left
    case Key.DirectionRight: .right
    case Key.PageUp: .pageUp
    case Key.PageDown: .pageDown
    case Key.MoveHome: .home
    case Key.MoveEnd: .end
    default: nil
    }
}
#endif
