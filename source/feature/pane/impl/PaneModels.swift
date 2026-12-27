import CorePresenter
import CorePrompts
import DataRexApi

public struct PaneState: UiState {
    /// Nil while it isn't known: just made, or closed.
    public var terminal: RexTerminal?
    public var link = RexLink.none
    /// The end of what the terminal shows.
    public var text = ""
    /// The question the program asks, when it shows one.
    public var prompt: Prompt?
    /// What is typed and not sent yet.
    public var draft = ""
    public var isSending = false
    public var keys: [TerminalKey] = PaneState.usualKeys
    public var quickReplies: [String] = ["yes", "no", "continue"]

    public init(terminal: RexTerminal? = nil, link: RexLink = .none, text: String = "", prompt: Prompt? = nil, draft: String = "", isSending: Bool = false) {
        self.terminal = terminal
        self.link = link
        self.text = text
        self.prompt = prompt
        self.draft = draft
        self.isSending = isSending
    }

    /// What a phone's keyboard lacks and agents ask for.
    public static let usualKeys = [TerminalKey(.escape), TerminalKey(.tab), TerminalKey(.tab, shift: true), TerminalKey(.up), TerminalKey(.down), TerminalKey(.left), TerminalKey(.right),
                              TerminalKey(.enter), TerminalKey("c"), TerminalKey("d"), TerminalKey("r"), TerminalKey(.backspace), TerminalKey(.pageUp), TerminalKey(.pageDown)]
}

public enum PaneEvent: UiEvent {
    case draftChanged(String)
    /// Types the draft and presses Enter.
    case sendClicked
    case quickReplyClicked(String)
    case keyClicked(TerminalKey)
    case optionClicked(Prompt.Option)
    case closeClicked
    case backClicked
}
