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

/// What the jump to the latest text turns the wheel by beyond what was counted, in case the estimate is short. The program stops at its end.
let notchesBeyondLatest = 50
/// What Latest turns the wheel by when nothing was counted: the program may have been scrolled far back without this page.
let notchesToAnyLatest = 500

public struct PaneState: UiState {
    /// Nil while it isn't known: just made, or closed.
    public var terminal: RexTerminal?
    /// This terminal, while the question whether to close it is up.
    public var closingTerminal: RexTerminal?
    public var link = RexLink.none
    /// The end of what the terminal shows, as it was last read.
    public var screen = TerminalScreen.empty
    /// The screen was read at least once, so one with no text is not one that is still on its way.
    public var isRead = false
    /// What the list shows: all of the history that was seen, oldest first.
    public var rows = TerminalScreen.empty
    /// A full-screen program's rows that do not scroll, above the list.
    public var header = TerminalScreen.empty
    /// The number of the first of `rows`, which stays with a row while others are put above it, and how often the list was started again.
    public var rowBase = 0, generation = 0
    /// There may be more above the list, and more is on its way.
    public var hasEarlier = false, isLoadingEarlier = false
    /// What the list was last asked to do.
    public var command: TerminalCommand?
    /// The question the program asks, when it shows one.
    public var prompt: Prompt?
    /// What is typed and not sent yet.
    public var draft = ""
    public var isSending = false
    /// A reply has somewhere to go: the terminal is known and the link to the server is up.
    public var canReply: Bool { if case .connected = link { terminal != nil } else { false } }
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
    /// How many lines of the list are below what the program shows, which is where it was scrolled back to.
    public var linesBack = 0
    /// The jump to the latest text is on its way.
    public var isJumpingToLatest = false

    public init() {}

    /// The terminal was read and has nothing to see.
    public var isBlank: Bool { isRead && rows.isEmpty && header.isEmpty }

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
    /// The reader is near the top of the list, or pulls past it; and the reader is back at its end after having been away.
    case topReached, endReached
    /// Whether the list stays at its end as text comes. While it does not, no row is taken from above the reader.
    case followingChanged(Bool)
    /// A page up the list, a page down, and to its end.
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
    /// Asks first: `closingTerminal` is set until one of the next two. Confirmed, the terminal is closed and the page is left.
    case closeClicked
    case closeConfirmed
    case closeDismissed
    case backClicked
}
