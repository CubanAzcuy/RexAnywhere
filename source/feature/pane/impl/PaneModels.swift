import CorePresenter
import CorePrompts
import DataRexApi

/// What is open above the reply field.
public enum PaneTray: String, Hashable, Sendable, Codable { case none, keys, quick }

/// Ready-made replies that belong together.
public struct QuickGroup: Hashable, Sendable {
    public var title: String
    public var replies: [String]

    public init(_ title: String, _ replies: [String]) {
        self.title = title
        self.replies = replies
    }
}

/// Which way the program's history is on its way to being scrolled.
public enum ScrollDirection: Hashable, Sendable { case older, newer }

/// What the jump to the latest text turns the wheel by beyond what was counted, in case the estimate is short. The program stops at its end.
let notchesBeyondLatest = 50

/// What PgUp and PgDn turn the wheel by, in a program that scrolls its own history: about a screenful.
let notchesPerPage = 15

public struct PaneState: UiState {
    /// Nil while it isn't known: just made, or closed.
    public var terminal: RexTerminal?
    public var link = RexLink.none
    /// The end of what the terminal shows.
    public var screen = TerminalScreen.empty
    /// The question the program asks, when it shows one.
    public var prompt: Prompt?
    /// What is typed and not sent yet.
    public var draft = ""
    public var isSending = false
    public var keys: [TerminalKey] = PaneState.usualKeys
    public var quickGroups = PaneState.usualQuickGroups
    /// Whether long lines wrap or the screen scrolls sideways.
    public var wraps = true
    public var tray = PaneTray.none
    /// The label of the terminal's session; empty if unknown.
    public var sessionLabel = ""
    /// The files on their way to the terminal; nil when none are.
    public var upload: UploadProgress?
    /// The program keeps the history itself (it is on the alternate screen), so scrolling past what shows is told to it.
    public var scrollsHistory = false
    /// Set from the moment the history is scrolled until the screen that follows is shown.
    public var scrolling: ScrollDirection?
    /// How many notches this app has turned the program's history back since the terminal was opened. An estimate of the lines.
    public var scrolledBack = 0
    /// The jump to the latest text is on its way.
    public var isJumpingToLatest = false

    public init(terminal: RexTerminal? = nil, link: RexLink = .none, screen: TerminalScreen = .empty, prompt: Prompt? = nil, draft: String = "", isSending: Bool = false,
                wraps: Bool = true, tray: PaneTray = .none, sessionLabel: String = "", upload: UploadProgress? = nil, scrollsHistory: Bool = false,
                scrolling: ScrollDirection? = nil, scrolledBack: Int = 0, isJumpingToLatest: Bool = false) {
        self.terminal = terminal
        self.link = link
        self.screen = screen
        self.prompt = prompt
        self.draft = draft
        self.isSending = isSending
        self.wraps = wraps
        self.tray = tray
        self.sessionLabel = sessionLabel
        self.upload = upload
        self.scrollsHistory = scrollsHistory
        self.scrolling = scrolling
        self.scrolledBack = scrolledBack
        self.isJumpingToLatest = isJumpingToLatest
    }

    public static let usualQuickGroups = [QuickGroup("Confirm", ["yes", "no"]), QuickGroup("Common", ["continue", "commit and push", "retry", "skip"])]

    /// What a phone's keyboard lacks and agents ask for.
    public static let usualKeys = [TerminalKey(.escape), TerminalKey(.tab), TerminalKey(.tab, shift: true), TerminalKey(.up), TerminalKey(.down), TerminalKey(.left), TerminalKey(.right),
                              TerminalKey(.enter), TerminalKey("c"), TerminalKey("d"), TerminalKey("r"), TerminalKey(.backspace), TerminalKey(.pageUp), TerminalKey(.pageDown)]
}

public enum PaneEvent: UiEvent {
    case draftChanged(String)
    /// Types the draft and presses Enter.
    case sendClicked
    case quickReplyClicked(String)
    /// Keys that are text, typed straight into the terminal.
    case typed(String)
    /// Pasted straight into the terminal, with no Enter.
    case pasted(String)
    case keyClicked(TerminalKey)
    case optionClicked(Prompt.Option)
    case wrapToggled
    /// Wheel notches for a program that scrolls its own history, negative towards older text.
    case scrolled(Int)
    /// A screenful towards older text, towards newer text, and all the way back to the newest.
    case olderClicked, newerClicked, latestClicked
    /// Opens that tray, or closes it if it is open.
    case trayClicked(PaneTray)
    /// Files of this device, to put on the terminal's machine; their paths are typed into it.
    case filesPicked([OutgoingFile])
    /// What was picked couldn't be read, or is too big.
    case pickFailed(String)
    /// Opens the terminal's text on a page of its own, to select from.
    case selectTextClicked
    /// All the text the terminal's view holds.
    case copyScreenClicked
    case closeClicked
    case backClicked
}
