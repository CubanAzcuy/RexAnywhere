import CoreTerminalUI
import DataRexApi
import DataServersApi
import DataServersFile
import Foundation
@testable import FeaturePaneImpl
@testable import SharedApp
import SwiftMultiplatformTerminal
import XCTest

/// The app in a terminal, drawn as text over a server in memory.
@MainActor
final class RexAnywhereTerminalTests: XCTestCase {
    private var folder = ""

    override func setUp() async throws { folder = newFolder() }
    override func tearDown() async throws { try? FileManager.default.removeItem(atPath: folder) }

    // MARK: Servers

    func testWithNoServerSaved_anAddressIsSavedConnectedAndItsSessionsShown() async {
        let world = World(folder: folder, saved: false)
        let screen = world.screen()
        await screen.untilShows("No server is saved.")
        XCTAssertEqual(world.rex.connected, [])
        screen.type("not an address://")
        screen.press(.enter)
        await screen.untilShows("Type the server's address")
        screen.press(.control("u"))
        screen.type("mac-mini:7777")
        screen.press(.enter)
        await screen.untilShows("▾ work")
        XCTAssertEqual(world.rex.connected, ["http://mac-mini:7777"])
        XCTAssertEqual(world.servers.all, [SavedServer(address: "http://mac-mini:7777")])
        // A second run reads it from the folder.
        let again = FileServers(folder: folder)
        XCTAssertEqual(again.current, "http://mac-mini:7777")
        screen.close()
    }

    func testTheSavedServersAreListed_oneIsChosen_andOneIsRemovedAfterAsking() async {
        let world = World(folder: folder)
        world.servers.save(SavedServer(address: "http://attic.example:7777"))
        let screen = world.screen()
        await screen.untilShows("▾ work")
        screen.press(.character("s"))
        await screen.untilShows("╭─ Servers")
        XCTAssertTrue(
            screen.frame.contains("Den") && screen.frame.contains("attic.example"),
            screen.shape
        )
        screen.press(.down, .enter)
        await screen.until(
            "a connection to the second server (connected: \(world.rex.connected.count))"
        ) { _ in world.rex.connected.last == "http://attic.example:7777" }
        await screen.untilShows("▾ work")
        XCTAssertEqual(world.servers.current, "http://attic.example:7777")

        screen.press(.character("s"))
        await screen.untilShows("╭─ Servers")
        screen.press(.character("d"))
        await screen.untilShows("Forget Den?")
        screen.press(.character("n"))
        await screen.untilGone("Forget Den?")
        XCTAssertEqual(world.servers.all.count, 2)
        screen.press(.character("d"))
        await screen.untilShows("Forget Den?")
        screen.press(.character("y"))
        await screen.until("one saved server left (now \(world.servers.all.count))") { _ in
            world.servers.all.map(\.address) == ["http://attic.example:7777"]
        }
        // Escape goes back to the sessions under it.
        screen.press(.escape)
        await screen.untilShows("▾ work")
        screen.close()
    }

    // MARK: The tree

    func testTheTreeShowsSessionsTabsAndTerminals_andFollowsTheServer() async {
        let world = World(folder: folder)
        let screen = world.screen()
        await screen.untilShows("▾ work")
        let frame = screen.frame
        XCTAssertTrue(frame.contains("╭─ Den"), frame)
        XCTAssertTrue(frame.contains("1 needs you"), frame)
        XCTAssertTrue(frame.contains("! Fix the login") && frame.contains("blocked"), frame)
        XCTAssertTrue(frame.contains("· zsh"), frame)

        // The agent goes on working: an event of the server.
        world.rex.snapshot = work.updating(terminal: "b1") {
            $0.status = ProgramStatus(state: .working)
        }
        await screen.untilShows("● Fix the login")
        XCTAssertFalse(screen.frame.contains("1 needs you"), screen.shape)

        // A session with a split tab comes: the tab is a row with its terminals under it.
        let left = RexTerminal(id: "b3", sessionId: "s2", windowId: "w3", label: "left"),
            right = RexTerminal(id: "b4", sessionId: "s2", windowId: "w3", label: "right")
        world.rex.snapshot = RexSnapshot(
            sessions: work.sessions + [
                RexSession(
                    id: "s2",
                    label: "play",
                    windows: [RexWindow(id: "w3", label: "split", terminals: [left, right])]
                )
            ]
        )
        await screen.untilShows("▾ play")
        XCTAssertTrue(
            screen.frame.contains("▸ split") && screen.frame.contains("· left")
                && screen.frame.contains("· right"),
            screen.shape
        )

        // The link is lost: the tree says so.
        world.rex.link = .failed(denAddress, reason: "The connection was lost.")
        await screen.untilShows("The connection was lost.")
        screen.close()
    }

    func testTheSelectedTerminalsTextIsBesideTheTree() async {
        let world = World(folder: folder)
        let screen = world.screen()
        // The first terminal is selected at the start.
        await screen.untilShows("hello from the agent")
        XCTAssertTrue(screen.frame.contains("╭─ Fix the login"), screen.shape)
        screen.press(.down)
        await screen.untilShows("file.txt")
        XCTAssertTrue(
            screen.frame.contains("╭─ zsh") && screen.frame.contains("$ ls"),
            screen.shape
        )
        XCTAssertFalse(screen.frame.contains("hello from the agent"), screen.shape)
        // What the terminal shows next is read by itself.
        world.rex.screens["b2"] = "$ ls\nfile.txt\n$ make\nbuilt"
        await screen.untilShows("built")
        XCTAssertEqual(world.rex.writes, [], "looking sends nothing")
        screen.close()
    }

    // MARK: Replying

    func testAReplyIsSentToTheTerminal_once_andTheFieldIsEmptied() async {
        let world = World(folder: folder)
        let screen = world.screen()
        await screen.untilShows("hello from the agent")
        screen.press(.down)
        await screen.untilShows("file.txt")
        screen.press(.enter)
        await screen.untilShows("Reply, then Enter")
        screen.type("ls -la")
        await screen.untilShows("› ls -la")
        XCTAssertEqual(world.rex.writes, [], "typing a reply sends nothing yet")
        screen.press(.enter)
        await screen.until(
            "one reply sent (sent: \(world.rex.sent.count), writes: \(world.rex.writes))"
        ) { _ in world.rex.sent == ["ls -la"] }
        await screen.untilShows("Reply, then Enter")
        XCTAssertEqual(world.rex.writes, ["send b2"])

        // A key the field cannot type.
        screen.press(.control("k"))
        await screen.untilShows("Send a key")
        screen.press(.enter)
        await screen.until("the key Esc pressed (pressed: \(world.rex.pressed))") { _ in
            world.rex.pressed == ["Esc"]
        }
        await screen.untilGone("Send a key")
        // Escape gives the keys back to the tree, where letters are commands again.
        screen.press(.escape)
        await screen.untilShows("enter open")
        screen.close()
    }

    func testANumberedQuestionIsAListOfAnswers_andAnAnswerSendsItsDigit() async {
        let world = World(folder: folder)
        world.rex.screens["b1"] = "Do you want to proceed?\n❯ 1. Yes\n  2. No"
        let screen = world.screen()
        await screen.untilShows("Do you want to proceed?")
        screen.press(.enter)
        await screen.untilShows("enter answer")
        screen.press(.down, .enter)
        await screen.until("the answer 2 pressed (pressed: \(world.rex.pressed))") { _ in
            world.rex.pressed == ["2"]
        }
        // The program asks the next thing: its digit answers that one.
        world.rex.screens["b1"] = "Overwrite the file?\n❯ 1. Yes\n  2. No"
        await screen.untilShows("Overwrite the file?")
        await screen.untilShows("enter answer")
        screen.press(.character("1"))
        await screen.until("the answers 2 and 1 pressed (pressed: \(world.rex.pressed))") { _ in
            world.rex.pressed == ["2", "1"]
        }
        XCTAssertEqual(world.rex.sent, [], "an answer is its digit, not a reply")
        // The reply field is there for a question too.
        world.rex.screens["b1"] = "Really?\n❯ 1. Yes\n  2. No"
        await screen.untilShows("Really?")
        await screen.untilShows("enter answer")
        screen.press(.character("r"))
        await screen.untilShows("Reply, then Enter")
        screen.close()
    }

    // MARK: New and close

    func testANewTabIsStartedInTheSelectedSession_andOpened() async {
        let world = World(folder: folder)
        let screen = world.screen()
        await screen.untilShows("hello from the agent")
        screen.press(.character("n"))
        await screen.untilShows("╭─ New tab")
        XCTAssertFalse(screen.frame.contains("Session name"), screen.shape)
        // Down in the command goes through the programs that are offered.
        screen.press(.down)
        // The field holds the first of them: a row with it alone, which the row that lists them all is not.
        await screen.until("the command field holding claude") {
            $0
                .split(separator: "\n")
                .contains { $0.contains("claude") && !$0.contains("codex") }
        }
        screen.press(.enter)
        await screen.until("one new tab started (writes: \(world.rex.writes))") { _ in
            world.rex.writes == ["new tab"]
        }
        XCTAssertEqual(world.rex.started, [TerminalProgram(command: "claude")])
        XCTAssertEqual(world.rex.startedIn, ["s1"])
        // The server tells of the new terminal: the tree selects it, and its text is beside it.
        let new = RexTerminal(id: "new-in-s1", sessionId: "s1", windowId: "w9", label: "fresh")
        world.rex.screens["new-in-s1"] = "a new prompt"
        world.rex.snapshot = RexSnapshot(sessions: [
            RexSession(
                id: "s1",
                label: "work",
                windows: work.sessions[0].windows + [RexWindow(id: "w9", terminals: [new])]
            )
        ])
        await screen.untilShows("a new prompt")
        XCTAssertTrue(screen.frame.contains("╭─ fresh"), screen.shape)
        // It stays: the tree does not put the terminal it rested on before back in its place.
        await screen.aWhile()
        XCTAssertTrue(
            screen.frame.contains("a new prompt") && screen.frame.contains("╭─ fresh"),
            screen.shape
        )
        screen.close()
    }

    func testANewSessionHasAName_andEscapeLeavesTheForm() async {
        let world = World(folder: folder)
        let screen = world.screen()
        await screen.untilShows("hello from the agent")
        screen.press(.character("N"))
        await screen.untilShows("╭─ New session")
        XCTAssertTrue(screen.frame.contains("Session name"), screen.shape)
        screen.press(.escape)
        await screen.untilGone("╭─ New session")
        await screen.untilShows("hello from the agent")
        XCTAssertEqual(world.rex.writes, [])
        screen.close()
    }

    func testClosingATerminalAsksFirst() async {
        let world = World(folder: folder)
        let screen = world.screen()
        await screen.untilShows("hello from the agent")
        screen.press(.down)
        await screen.untilShows("file.txt")
        screen.press(.character("x"))
        await screen.untilShows("Close zsh?")
        screen.press(.character("n"))
        await screen.untilGone("Close zsh?")
        await screen.aWhile()
        XCTAssertEqual(world.rex.closed, [])
        screen.press(.character("x"))
        await screen.untilShows("Close zsh?")
        screen.press(.character("y"))
        await screen.until("the terminal b2 closed (closed: \(world.rex.closed))") { _ in
            world.rex.closed == ["b2"]
        }
        // The tree still has the keys.
        screen.press(.up)
        await screen.untilShows("hello from the agent")
        screen.close()
    }

    func testClosingASessionAsksFirst() async {
        let world = World(folder: folder)
        let screen = world.screen()
        await screen.untilShows("hello from the agent")
        // The session's own row is above the first terminal.
        screen.press(.up, .character("x"))
        await screen.untilShows("Close work and its 2 terminals?")
        screen.press(.character("n"))
        await screen.untilGone("Close work")
        await screen.aWhile()
        XCTAssertEqual(world.rex.closed, [])
        screen.press(.character("x"))
        await screen.untilShows("Close work and its 2 terminals?")
        screen.press(.character("y"))
        await screen.until("the session s1 closed (closed: \(world.rex.closed))") { _ in
            world.rex.closed == ["s1"]
        }
        screen.close()
    }

    // MARK: Forms

    func testInANarrowWindowTheTreeAndTheTextTakeTurns() async {
        let world = World(folder: folder)
        let screen = world.screen(columns: 60, rows: 20)
        await screen.untilShows("▾ work")
        await screen.aWhile()
        XCTAssertFalse(screen.frame.contains("hello from the agent"), screen.shape)
        screen.press(.enter)
        await screen.untilShows("hello from the agent")
        XCTAssertFalse(screen.frame.contains("▾ work"), screen.shape)
        screen.press(.escape)
        await screen.untilShows("▾ work")
        XCTAssertFalse(screen.frame.contains("hello from the agent"), screen.shape)
        // Wider, both are there.
        screen.resize(columns: 110, rows: 30)
        await screen.untilShows("hello from the agent")
        XCTAssertTrue(screen.frame.contains("▾ work"), screen.shape)
        for row in screen.frame.split(separator: "\n") {
            XCTAssertLessThanOrEqual(textWidth(String(row)), 110)
        }
        screen.close()
    }

    // MARK: Tab names

    func testRowsAreNamedByTheTab_withTheTaskBesideIt() async {
        let windows = namedAndUnnamedTabs()
        let world = World(
            folder: folder,
            snapshot: RexSnapshot(sessions: [RexSession(id: "s1", label: "work", windows: windows)])
        )
        let screen = world.screen()
        await screen.untilShows("▾ work")
        let frame = screen.frame
        for row in [
            "api · Fix the login", "· zsh", "▸ deploy", "Run the tests", "/srv/logs", "▸ Tab",
            "left", "right"
        ] {
            XCTAssertTrue(frame.contains(row), "\(row)\n\(frame)")
        }
        XCTAssertFalse(
            frame.contains("Window 0a1b") || frame.contains("Window 1234")
                || frame.contains("deploy · "),
            frame
        )
        screen.close()
    }

    /// Tabs with a name and with Rex's own, with one terminal and with two.
    private func namedAndUnnamedTabs() -> [RexWindow] {
        let build = RexTerminal(
            id: "b1",
            sessionId: "s1",
            windowId: "w1",
            title: "✳ Fix the login",
            program: "claude",
            tabLabel: "api"
        )
        let plain = RexTerminal(
            id: "b2",
            sessionId: "s1",
            windowId: "w2",
            label: "shell",
            program: "zsh",
            tabLabel: "Window 0a1b2c3d"
        )
        let tests = RexTerminal(
            id: "b3",
            sessionId: "s1",
            windowId: "w3",
            title: "Run the tests",
            program: "codex",
            tabLabel: "deploy"
        )
        let logs = RexTerminal(
            id: "b4",
            sessionId: "s1",
            windowId: "w3",
            program: "zsh",
            directory: "/srv/logs",
            tabLabel: "deploy"
        )
        let spare = RexTerminal(
            id: "b5",
            sessionId: "s1",
            windowId: "w4",
            label: "left",
            tabLabel: "Window 1234abcd"
        )
        let other = RexTerminal(
            id: "b6",
            sessionId: "s1",
            windowId: "w4",
            label: "right",
            tabLabel: "Window 1234abcd"
        )
        return [
            RexWindow(id: "w1", label: "api", terminals: [build]),
            RexWindow(id: "w2", label: "Window 0a1b2c3d", terminals: [plain]),
            RexWindow(id: "w3", label: "deploy", terminals: [tests, logs]),
            RexWindow(id: "w4", label: "Window 1234abcd", terminals: [spare, other])
        ]
    }

    func testATabIsRenamed_andEscapeLeavesItsName() async {
        let world = World(folder: folder)
        let screen = world.screen()
        await screen.untilShows("hello from the agent")
        screen.press(.down, .character("r"))
        await screen.untilShows("Rename tab")
        screen.type("nope")
        screen.press(.escape)
        await screen.untilGone("Rename tab")
        await screen.aWhile()
        XCTAssertEqual(world.rex.writes, [])
        XCTAssertNil(screen.exitCode)

        // Enter with nothing changed sends nothing either.
        screen.press(.character("r"))
        await screen.untilShows("Rename tab")
        screen.press(.enter)
        await screen.untilGone("Rename tab")
        await screen.aWhile()
        XCTAssertEqual(world.rex.writes, [])

        // The tree has the keys again. A letter that is one of the tree's is only text in the field.
        screen.press(.character("r"))
        await screen.untilShows("Rename tab")
        screen.type("nightly x")
        screen.press(.tab, .up, .enter)
        await screen.until("the tab w2 renamed (writes: \(world.rex.writes))") { _ in
            world.rex.writes == ["rename s1 w2 nightly x"]
        }
        await screen.untilGone("Rename tab")
        await screen.untilShows("· nightly x")

        // The field starts with the name the tab has; an empty one takes it away.
        screen.press(.character("r"))
        await screen.untilShows("Rename tab")
        screen.press(.control("u"), .enter)
        await screen.until("the name taken away (writes: \(world.rex.writes))") { _ in
            world.rex.writes.last == "rename s1 w2 "
        }
        await screen.untilShows("· zsh")

        // A session's row has no tab.
        screen.press(.home, .character("r"))
        await screen.aWhile()
        XCTAssertFalse(screen.frame.contains("Rename tab"), screen.shape)
        screen.close()
    }

    func testARefusedRenameIsToldAtTheBottom() async {
        let world = World(folder: folder)
        world.rex.refusal = RexFailure(
            code: "conflict",
            message: "That name is not allowed.",
            status: 409
        )
        let screen = world.screen()
        await screen.untilShows("hello from the agent")
        screen.press(.character("r"))
        await screen.untilShows("Rename tab")
        screen.type("api")
        screen.press(.enter)
        await screen.untilShows("That name is not allowed.")
        screen.close()
    }

    // MARK: The terminal the command runs in

    func testItsOwnTerminalIsNeverReadNorWrittenTo() async {
        let world = World(folder: folder)
        let screen = world.screen(ownTerminalId: "b1")
        await screen.untilShows("you are here")
        await screen.untilShows("This is the terminal you are looking through.")
        screen.press(.enter)
        await screen.untilShows("esc back")
        screen.type("rm -rf")
        screen.press(.enter)
        await screen.aWhile()
        XCTAssertFalse(world.rex.screenReads.contains("b1"), "its own text is not read")
        XCTAssertEqual(world.rex.writes, [])
        // Closing it from inside itself is not offered.
        screen.press(.escape)
        await screen.untilShows("enter open")
        screen.press(.character("x"))
        await screen.aWhile()
        XCTAssertFalse(screen.frame.contains("Close terminal"), screen.shape)
        // Another terminal is read as ever.
        screen.press(.down)
        await screen.untilShows("file.txt")
        screen.close()
    }

    // MARK: Only looking

    func testReadOnly_nothingReachesTheServer() async {
        let world = World(folder: folder)
        world.rex.screens["b1"] = "Do you want to proceed?\n❯ 1. Yes\n  2. No"
        let screen = world.screen(readOnly: true)
        await screen.untilShows("Do you want to proceed?")
        XCTAssertTrue(screen.frame.contains("read only"), screen.shape)
        for key in ["n", "N", "x", "r"] { screen.press(.character(Character(key))) }
        screen.press(.enter)
        await screen.untilShows("Read only: replies are off.")
        screen.type("1yes")
        screen.press(.enter, .control("k"), .pageUp, .pageDown)
        await screen.aWhile()
        XCTAssertEqual(world.rex.writes, [])
        XCTAssertFalse(
            screen.frame.contains("New tab") || screen.frame.contains("Rename tab")
                || screen.frame.contains("Close") || screen.frame.contains("Send a key"),
            screen.shape
        )
        screen.close()
    }

    // MARK: Leaving

    func testEscapeOnTheTreeAsksOnceAndThenQuits() async {
        let world = World(folder: folder)
        let screen = world.screen()
        await screen.untilShows("hello from the agent")
        screen.press(.escape)
        await screen.untilShows(pressAgainToQuit)
        XCTAssertNil(screen.exitCode)
        screen.press(.escape)
        await screen.until(
            "the command ended with code 0 (code: \(String(describing: screen.exitCode)))"
        ) { _ in screen.exitCode == 0 }
        screen.close()
    }
}
