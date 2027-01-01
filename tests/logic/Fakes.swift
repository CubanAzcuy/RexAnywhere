import CoreNavigation
import CorePresenter
import DataRexApi
import DataServersApi
import SwiftMultiplatformMolecule
import SwiftMultiplatformNavigation
import SwiftMultiplatformRuntime
import XCTest

/// A server in memory: what the screens ask of it is written down, and tests set what it shows.
final class FakeRex: RexRepository {
    private let linkState = mutableStateOf(RexLink.none)
    private let snapshotState = mutableStateOf(RexSnapshot())
    var screens: [String: String] = [:]
    var sent: [String] = [], typed: [String] = [], pasted: [String] = [], inOrder: [String] = [], pressed: [String] = [], closed: [String] = [], started: [TerminalProgram] = []
    var failure: Error?

    var onChange: (() -> Void)?
    var link: RexLink { get { linkState.value } set { linkState.value = newValue; onChange?() } }
    var snapshot: RexSnapshot { get { snapshotState.value } set { snapshotState.value = newValue; onChange?() } }

    func connect(to address: String) { link = .connected(address) }
    func disconnect() { link = .none }
    /// Where the shown text begins in the whole of it, and what a fetch of what is above brings, by the place it is asked before.
    var starts: [String: Int] = [:]
    var chunks: [Int: TerminalScreen] = [:]
    var fetched: [Int] = []
    func screen(of terminal: RexTerminal) async throws -> TerminalScreen {
        var screen = TerminalScreen(plain: screens[terminal.id] ?? "")
        screen.start = starts[terminal.id] ?? 0
        return screen
    }
    func earlier(of terminal: RexTerminal, before start: Int) async throws -> TerminalScreen {
        fetched.append(start)
        if let failure { throw failure }
        return chunks[start] ?? .empty
    }
    var unwrappedTexts: [String: String] = [:]
    /// One for each read of the text: whether it was unwrapped.
    var textReads: [Bool] = []
    func text(of terminal: RexTerminal, unwrapped: Bool) async throws -> String {
        textReads.append(unwrapped)
        if let failure { throw failure }
        return (unwrapped ? unwrappedTexts[terminal.id] : nil) ?? screens[terminal.id] ?? ""
    }
    private var copyListeners: [AsyncStream<ProgramCopy>.Continuation] = []
    var copyReaders = 0
    func programCopies() -> AsyncStream<ProgramCopy> {
        let (stream, continuation) = AsyncStream<ProgramCopy>.makeStream()
        copyListeners.append(continuation)
        copyReaders += 1
        return stream
    }
    func programCopied(_ copy: ProgramCopy) { for listener in copyListeners { listener.yield(copy) } }
    func text(of copy: ProgramCopy, in terminal: RexTerminal) async throws -> String { copy.text ?? "read \(copy.id ?? 0)" }
    var terminalModes: [String: TerminalModes] = [:]
    var scrolled: [Int] = []
    /// What the program shows after each scroll.
    var screensAfterScroll: [String] = []
    func modes(of terminal: RexTerminal) async throws -> TerminalModes { terminalModes[terminal.id] ?? TerminalModes() }
    /// Whether the program reads whole lines, and what the screen shows once something is typed.
    var takesLines = true
    var screenAfterTyping: String?
    func readsLines(of terminal: RexTerminal) async throws -> Bool { takesLines }
    func scroll(_ lines: Int, in terminal: RexTerminal) async throws {
        try await Task.sleep(for: typingDelay)
        if let failure { throw failure }
        scrolled.append(lines)
        inOrder.append("scroll \(lines)")
        if !screensAfterScroll.isEmpty { screens[terminal.id] = screensAfterScroll.removeFirst() }
    }
    func send(_ text: String, to terminal: RexTerminal) async throws {
        try await Task.sleep(for: typingDelay)
        if let failure { throw failure }
        sent.append(text)
    }
    /// How long a typed piece takes to arrive.
    var typingDelay = Duration.zero
    func type(_ text: String, in terminal: RexTerminal) async throws {
        try await Task.sleep(for: typingDelay)
        if let failure { throw failure }
        typed.append(text)
        inOrder.append(text)
        if let screenAfterTyping { screens[terminal.id] = screenAfterTyping }
    }
    func paste(_ text: String, to terminal: RexTerminal) async throws { pasted.append(text) }
    func press(_ key: TerminalKey, in terminal: RexTerminal) async throws {
        pressed.append(key.label)
        inOrder.append(key.label)
    }
    var uploads: [[OutgoingFile]] = []
    /// While true an upload stays half way.
    var holdsUploads = false
    func upload(_ files: [OutgoingFile], to terminal: RexTerminal, progress: @escaping @MainActor (UploadProgress) -> Void) async throws {
        uploads.append(files)
        let total = files.reduce(0) { $0 + $1.bytes.count }
        await progress(UploadProgress(name: files[0].name, sent: total / 2, total: total))
        while holdsUploads { try await Task.sleep(for: .milliseconds(5)) }
        if let failure { throw failure }
    }
    func newSession(label: String, _ program: TerminalProgram) async throws -> String {
        if let failure { throw failure }
        started.append(program)
        return "new"
    }
    func newWindow(in sessionId: String, _ program: TerminalProgram) async throws -> String {
        started.append(program)
        return "new-in-\(sessionId)"
    }
    func rename(window: RexWindow, in sessionId: String, to label: String) async throws {}
    func close(_ terminal: RexTerminal) async throws { closed.append(terminal.id) }
    func close(session id: String) async throws { closed.append(id) }
}

final class FakeServers: ServersRepository {
    var all: [SavedServer] = []
    var current: String?
    func save(_ server: SavedServer) { all = all.filter { $0.address != server.address } + [server] }
    func remove(_ server: SavedServer) { all.removeAll { $0.address == server.address } }
    func setCurrent(_ address: String?) { current = address }
    var notifiesWhenWaiting = true { didSet { onChange?() } }
    func setNotifiesWhenWaiting(_ notifies: Bool) { notifiesWhenWaiting = notifies }
    var askedForNotifications = false
    func setAskedForNotifications() { askedForNotifications = true }
    var areNotificationsBlocked = false
    func setNotificationsBlocked(_ blocked: Bool) { areNotificationsBlocked = blocked }
    var onChange: (() -> Void)?
}

let agent = RexTerminal(id: "b1", sessionId: "s1", windowId: "w1", title: "Fix the login", program: "claude", status: ProgramStatus(state: .blocked, waiting: .permission, app: "claude-code"))
let shell = RexTerminal(id: "b2", sessionId: "s1", windowId: "w2", label: "shell", program: "zsh", directory: "~/code")
let work = RexSnapshot(sessions: [RexSession(id: "s1", label: "work", windows: [RexWindow(id: "w1", terminals: [agent]), RexWindow(id: "w2", terminals: [shell])])])

/// A presenter without a screen: events go in through the sink, as from the screen. `cover` puts another screen on top and `show` takes it away.
/// `stop` and a new one with the same stores are what Android does to an activity.
@MainActor
final class PresenterTester<P: Presenter> {
    let navigator = RecordingNavigator()
    private let lifecycle = Lifecycle(initial: .resumed)
    private let presenter: MoleculePresenter<Screen<P.State, P.Event>>
    private var states: [P.State] = []
    private var reading: Task<Void, Never>?

    init(owner: SimpleViewModelStoreOwner = SimpleViewModelStoreOwner(), saved: SaveableStateRegistry = SaveableStateRegistry(), _ make: @escaping () -> P) {
        presenter = presentHeadless { [navigator, lifecycle] in
            var screen: Screen<P.State, P.Event>?
            CompositionLocalProvider(LocalSaveableStateRegistry.provides(saved), LocalViewModelStoreOwner.provides(owner), LocalLifecycle.provides(lifecycle)) {
                screen = rememberPresenter(make).present(navigator: navigator)
            }
            return screen!
        }
        let values = presenter.values
        reading = Task { @MainActor [weak self] in for await s in values { self?.states.append(s.state) } }
    }

    func send(_ event: P.Event) { presenter.currentValue.eventSink(event) }

    func cover() { lifecycle.moveTo(.created) }
    func show() { lifecycle.moveTo(.resumed) }

    func stop() {
        reading?.cancel()
        presenter.dispose()
    }

    /// The next state for which `isIt` holds. If none comes the test fails instead of hanging.
    @discardableResult
    func state(file: StaticString = #filePath, line: UInt = #line, where isIt: (P.State) -> Bool) async throws -> P.State {
        for _ in 0 ..< 600 {
            while !states.isEmpty {
                let next = states.removeFirst()
                if isIt(next) { return next }
            }
            try await Task.sleep(for: .milliseconds(5))
        }
        XCTFail("That state did not come. The last one: \(current)", file: file, line: line)
        throw CancellationError()
    }

    var screen: Screen<P.State, P.Event> { presenter.currentValue }
    var current: P.State { screen.state }
    func settle() async throws { try await Task.sleep(for: .milliseconds(100)) }

    /// Waits until `isIt` holds, for something that happens away from the state, such as a call to the fake server. A fixed wait is not
    /// enough there: on a busy machine the call can come later. If it never holds the test fails instead of hanging.
    func until(file: StaticString = #filePath, line: UInt = #line, _ isIt: () -> Bool) async throws {
        for _ in 0 ..< 600 {
            if isIt() { return }
            try await Task.sleep(for: .milliseconds(5))
        }
        XCTFail("That did not happen.", file: file, line: line)
    }
}
