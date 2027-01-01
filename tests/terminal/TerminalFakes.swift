import CoreTerminalUI
import DataRexApi
import DataRexReadOnly
import DataServersApi
import DataServersFile
import Foundation
@testable import SharedApp
import SwiftMultiplatformRuntime
import SwiftMultiplatformTerminal
import XCTest

/// A server in memory: what the screens ask of it is written down, and tests set what it shows. Nothing here is a real server's.
final class FakeRex: RexRepository {
    private let linkState = mutableStateOf(RexLink.none)
    private let snapshotState = mutableStateOf(RexSnapshot())
    var screens: [String: String] = [:]
    /// The terminals whose text was read, one for each read.
    var screenReads: [String] = []
    var connected: [String] = []
    var sent: [String] = [], typed: [String] = [], pasted: [String] = [], pressed: [String] = [], closed: [String] = [], scrolled: [Int] = []
    var started: [TerminalProgram] = [], startedIn: [String?] = [], labels: [String] = []
    /// Everything that would change the server, in the order it came.
    var writes: [String] = []
    /// What a rename is answered with, when the server is to refuse it.
    var refusal: RexFailure?

    var onChange: (() -> Void)?
    var link: RexLink { get { linkState.value } set { linkState.value = newValue; onChange?() } }
    var snapshot: RexSnapshot { get { snapshotState.value } set { snapshotState.value = newValue; onChange?() } }

    func connect(to address: String) {
        connected.append(address)
        link = .connected(address)
    }
    func disconnect() { link = .none }

    func screen(of terminal: RexTerminal) async throws -> TerminalScreen {
        screenReads.append(terminal.id)
        return TerminalScreen(plain: screens[terminal.id] ?? "")
    }
    func earlier(of terminal: RexTerminal, before start: Int) async throws -> TerminalScreen { .empty }
    func text(of terminal: RexTerminal, unwrapped: Bool) async throws -> String { screens[terminal.id] ?? "" }
    func programCopies() -> AsyncStream<ProgramCopy> { AsyncStream { _ in } }
    func text(of copy: ProgramCopy, in terminal: RexTerminal) async throws -> String { copy.text ?? "" }
    func modes(of terminal: RexTerminal) async throws -> TerminalModes { TerminalModes() }
    func readsLines(of terminal: RexTerminal) async throws -> Bool { true }

    func scroll(_ lines: Int, in terminal: RexTerminal) async throws { scrolled.append(lines); writes.append("scroll") }
    func send(_ text: String, to terminal: RexTerminal) async throws { sent.append(text); writes.append("send \(terminal.id)") }
    func type(_ text: String, in terminal: RexTerminal) async throws { typed.append(text); writes.append("type \(terminal.id)") }
    func paste(_ text: String, to terminal: RexTerminal) async throws { pasted.append(text); writes.append("paste \(terminal.id)") }
    func press(_ key: TerminalKey, in terminal: RexTerminal) async throws { pressed.append(key.label); writes.append("press \(terminal.id)") }
    func upload(_ files: [OutgoingFile], to terminal: RexTerminal, progress: @escaping @MainActor (UploadProgress) -> Void) async throws { writes.append("upload") }
    func newSession(label: String, _ program: TerminalProgram) async throws -> String {
        started.append(program); startedIn.append(nil); labels.append(label); writes.append("new session")
        return "new"
    }
    func newWindow(in sessionId: String, _ program: TerminalProgram) async throws -> String {
        started.append(program); startedIn.append(sessionId); writes.append("new tab")
        return "new-in-\(sessionId)"
    }
    /// Does what the server does: the tab has the name, and so do its terminals.
    func rename(window: RexWindow, in sessionId: String, to label: String) async throws {
        writes.append("rename \(sessionId) \(window.id) \(label)")
        if let refusal { throw refusal }
        var next = snapshot
        for s in next.sessions.indices where next.sessions[s].id == sessionId {
            for w in next.sessions[s].windows.indices where next.sessions[s].windows[w].id == window.id {
                next.sessions[s].windows[w].label = label
                for t in next.sessions[s].windows[w].terminals.indices { next.sessions[s].windows[w].terminals[t].tabLabel = label }
            }
        }
        snapshot = next
    }
    func close(_ terminal: RexTerminal) async throws { closed.append(terminal.id); writes.append("close \(terminal.id)") }
    func close(session id: String) async throws { closed.append(id); writes.append("close \(id)") }
}

let agent = RexTerminal(id: "b1", sessionId: "s1", windowId: "w1", title: "Fix the login", program: "claude", status: ProgramStatus(state: .blocked, waiting: .permission, app: "claude-code"))
let shell = RexTerminal(id: "b2", sessionId: "s1", windowId: "w2", label: "shell", program: "zsh", directory: "~/code")
let work = RexSnapshot(sessions: [RexSession(id: "s1", label: "work", windows: [RexWindow(id: "w1", terminals: [agent]), RexWindow(id: "w2", terminals: [shell])])])
let denAddress = "http://den.example:7777"

/// The app over a server in memory and a folder of the test's own.
@MainActor
final class World {
    let rex = FakeRex()
    let folder: String
    let servers: FileServers
    private(set) var wiring: TerminalWiring!

    /// `saved`: a server that was used before, so the app starts on its sessions.
    init(folder: String, saved: Bool = true, snapshot: RexSnapshot = work) {
        self.folder = folder
        servers = FileServers(folder: folder)
        rex.snapshot = snapshot
        rex.screens = ["b1": "hello from the agent", "b2": "$ ls\nfile.txt"]
        if saved {
            servers.save(SavedServer(address: denAddress, name: "Den"))
            servers.setCurrent(denAddress)
        }
    }

    func screen(columns: Int = 110, rows: Int = 30, ownTerminalId: String? = nil, readOnly: Bool = false) -> TerminalTest {
        let wiring = TerminalWiring(rex: readOnly ? ReadOnlyRex(rex) : rex, servers: servers, ownTerminalId: ownTerminalId, readOnly: readOnly)
        self.wiring = wiring
        connectAtStart(wiring, asked: nil, here: nil)
        return TerminalTest(columns: columns, rows: rows, fullscreen: true) { RexAnywhereTerminal(wiring) }
    }
}

extension TerminalTest {
    /// What is on screen without its text: the panels' titles, how many rows there are, and the last rows, where the keys and
    /// the notices are. Enough to see which screen a failure happened on.
    var shape: String {
        let rows = frame.split(separator: "\n", omittingEmptySubsequences: false).map(String.init)
        let titles = rows.first { $0.contains("╭") } ?? "(no panel)"
        return "panels: \(titles) | rows: \(rows.count) | last rows: " + rows.suffix(3).joined(separator: " / ")
    }

    /// Lets the app work until `isIt` holds for what is on screen: its presenters wait for real time, so the clock of the test and a
    /// moment of real time both go by. A wait that runs out says what it waited for and where, also as a plain line in the output:
    /// the failure alone was not always in the log of a run.
    /// `what` is worked out when the wait has run out, so it can say how far things got.
    func until(_ what: @autoclosure () -> String, file: StaticString = #filePath, line: UInt = #line, _ isIt: (String) -> Bool) async {
        for _ in 0 ..< 400 {
            if isIt(frame) { return }
            await advance(50)
            try? await Task.sleep(for: .milliseconds(5))
        }
        let words = "Waited in vain for: \(what()). On screen: \(shape)"
        print("WAIT FAILED \(file):\(line): \(words)")
        XCTFail(words, file: file, line: line)
    }

    func untilShows(_ text: String, file: StaticString = #filePath, line: UInt = #line) async {
        await until("the text '\(text)' on screen", file: file, line: line) { $0.contains(text) }
    }

    func untilGone(_ text: String, file: StaticString = #filePath, line: UInt = #line) async {
        await until("the text '\(text)' to leave the screen", file: file, line: line) { !$0.contains(text) }
    }

    /// A while in which nothing should happen: for asserting that it did not.
    func aWhile() async {
        for _ in 0 ..< 12 {
            await advance(50)
            try? await Task.sleep(for: .milliseconds(5))
        }
    }
}

func newFolder() -> String {
    let folder = NSTemporaryDirectory() + "rexanywhere-terminal-tests-" + UUID().uuidString
    try! FileManager.default.createDirectory(atPath: folder, withIntermediateDirectories: true)
    return folder
}
