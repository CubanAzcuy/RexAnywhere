@_exported import CoreRex

/// How the link to the server is.
public enum RexLink: Hashable, Sendable, Codable {
    case none
    /// `address` as the person typed it.
    case connecting(String)
    case connected(String)
    /// Why not; it keeps trying.
    case failed(String, reason: String)

    public var address: String? {
        switch self {
        case .none: nil
        case .connecting(let address), .connected(let address), .failed(let address, _): address
        }
    }

    /// The address as a person may see it, on screen or in a notice: a password in it is left out, its user name stays.
    public var shownAddress: String? { address.map(withoutPassword) }
}

/// `address` without the password written in it after a user name (`http://name:secret@host` becomes `http://name@host`).
public func withoutPassword(_ address: String) -> String {
    address.replacingOccurrences(of: "^([A-Za-z][A-Za-z0-9+.-]*://[^/@:?#]*):[^@/?#]*@", with: "$1@", options: .regularExpression)
}

/// A program to start in a new terminal.
public struct TerminalProgram: Hashable, Sendable, Codable {
    /// Empty for a shell. Otherwise a command line, which the shell reads: `claude`, `codex --full-auto`.
    public var command: String
    /// Empty for the home directory.
    public var directory: String

    public init(command: String = "", directory: String = "") {
        self.command = command
        self.directory = directory
    }
}

/// Something a program in a terminal copied to the clipboard (OSC 52).
public struct ProgramCopy: Hashable, Sendable {
    public var terminalId: String
    /// Where the server keeps it, for a little while; nil on an older server.
    public var id: Int?
    /// Nil when it was too large to be told, or is empty.
    public var text: String?
    /// How long the text is.
    public var bytes: Int

    public init(terminalId: String, id: Int? = nil, text: String? = nil, bytes: Int = 0) {
        self.terminalId = terminalId
        self.id = id
        self.text = text
        self.bytes = bytes
    }
}

/// One Rex server: what runs on it, kept up to date while connected, and what can be done to it. Main thread only.
/// `link` and `snapshot` are state: a composable that reads them is drawn again when they change.
public protocol RexRepository: AnyObject {
    var link: RexLink { get }
    var snapshot: RexSnapshot { get }
    /// Called after each change of `link` or `snapshot`, also with no screen to draw. For one listener.
    var onChange: (() -> Void)? { get set }

    /// Connects, and connects again whenever the link is lost, until `disconnect` or another `connect`.
    func connect(to address: String)
    func disconnect()

    /// The end of what the terminal shows, with its styles: at most the last 1500 lines.
    func screen(of terminal: RexTerminal) async throws -> TerminalScreen
    /// What stands before byte `start` of the server's text, with a little of what comes after it, to fit it to what is already there.
    func earlier(of terminal: RexTerminal, before start: Int) async throws -> TerminalScreen
    /// The end of what the terminal shows as plain text, limited as `screen(of:)`. `unwrapped` joins the lines the terminal wrapped.
    func text(of terminal: RexTerminal, unwrapped: Bool) async throws -> String
    /// What programs in any terminal copy from now on, until the reader stops.
    func programCopies() -> AsyncStream<ProgramCopy>
    /// The whole of what was copied.
    func text(of copy: ProgramCopy, in terminal: RexTerminal) async throws -> String
    /// What the program has asked of the terminal, as far as scrolling goes.
    func modes(of terminal: RexTerminal) async throws -> TerminalModes
    /// Whether what is typed reaches the program a line at a time, when it is Enter that hands it over. A program that reads single keys,
    /// or edits the line itself, has turned that off.
    func readsLines(of terminal: RexTerminal) async throws -> Bool
    /// Turns the mouse wheel over the program by that many notches, negative towards older text. Nothing is typed unless the program
    /// scrolls its own history.
    func scroll(_ lines: Int, in terminal: RexTerminal) async throws
    /// Types `text` as a paste, so a line break in it doesn't send it, and then presses Enter.
    func send(_ text: String, to terminal: RexTerminal) async throws
    /// Types `text` as keys would, with no Enter and no paste marks.
    func type(_ text: String, in terminal: RexTerminal) async throws
    /// Pastes `text`, with no Enter.
    func paste(_ text: String, to terminal: RexTerminal) async throws
    func press(_ key: TerminalKey, in terminal: RexTerminal) async throws
    /// Puts the files on the terminal's machine; the server then pastes their paths into the terminal, in this order. Either all of the paths
    /// are typed or it throws.
    func upload(_ files: [OutgoingFile], to terminal: RexTerminal, progress: @escaping @MainActor (UploadProgress) -> Void) async throws

    /// A new session with one tab. Returns the id of its terminal.
    func newSession(label: String, _ program: TerminalProgram) async throws -> String
    /// A new tab in a session. Returns the id of its terminal.
    func newWindow(in sessionId: String, _ program: TerminalProgram) async throws -> String
    func rename(window: RexWindow, in sessionId: String, to label: String) async throws
    func close(_ terminal: RexTerminal) async throws
    func close(session id: String) async throws
}
