import CorePresenter
import CoreUI
import DataRexApi
import FeaturePaneApi
@testable import FeaturePaneImpl
import XCTest

let agentModes = TerminalModes(isAlternateScreen: true, reportsMouse: true, usesSgrMouse: true, alternateScroll: true)

final class ScrollInputTests: XCTestCase {
    func testModes_areReadFromTheServersAnswer() throws {
        let answer = try XCTUnwrap(JSONValue(parsing: """
        {"screen":"alternate","modes":[{"name":"insert","number":4,"ansi":true,"set":true},{"name":"cursor_keys","number":1,"set":false},
        {"name":"mouse_event_button","number":1002,"set":true},{"name":"mouse_format_sgr","number":1006,"set":true},
        {"name":"mouse_alternate_scroll","number":1007,"set":true}]}
        """))
        XCTAssertEqual(TerminalModes(answer), agentModes)
        XCTAssertEqual(TerminalModes(["screen": "primary", "modes": .null]), TerminalModes())
    }

    func testSgrMouse_oneWheelEventANotch() {
        XCTAssertEqual(agentModes.scrollInput(-2), "\u{1B}[<64;10;10M\u{1B}[<64;10;10M")
        XCTAssertEqual(agentModes.scrollInput(1), "\u{1B}[<65;10;10M")
        XCTAssertEqual(agentModes.scrollInput(0), "")
    }

    func testMouseWithoutSgr_theOldForm() {
        let old = TerminalModes(isAlternateScreen: true, reportsMouse: true)
        XCTAssertEqual(Array(old.scrollInput(-1).utf8), [27, 91, 77, 96, 42, 42])
        XCTAssertEqual(Array(old.scrollInput(1).utf8), [27, 91, 77, 97, 42, 42])
    }

    func testNoMouse_arrowsOnTheAlternateScreen() {
        var modes = TerminalModes(isAlternateScreen: true, alternateScroll: true)
        XCTAssertEqual(modes.scrollInput(-2), "\u{1B}[A\u{1B}[A")
        XCTAssertEqual(modes.scrollInput(1), "\u{1B}[B")
        modes.usesApplicationCursorKeys = true
        XCTAssertEqual(modes.scrollInput(-1), "\u{1B}OA")
    }

    func testNothingIsTypedOnThePrimaryScreen_orWithoutAWay() {
        var shell = agentModes
        shell.isAlternateScreen = false
        XCTAssertEqual(shell.scrollInput(-5), "")
        XCTAssertFalse(shell.scrollsItsHistory)
        XCTAssertEqual(TerminalModes(isAlternateScreen: true).scrollInput(-5), "")
    }

    func testOneWriteHasALimit() {
        XCTAssertEqual(TerminalModes(isAlternateScreen: true, alternateScroll: true).scrollInput(-10_000).utf8.count, TerminalModes.mostNotches * 3)
    }

    func testNotches_oneForEachLineOfTravel() {
        var notches = Notches(lineHeight: 10)
        XCTAssertEqual(notches.pull(6), 0)
        XCTAssertEqual(notches.pull(6), -1)
        XCTAssertEqual(notches.pull(30), -3)
        XCTAssertEqual(notches.pull(-9), 0)          // turned back: what was left over is gone
        XCTAssertEqual(notches.pull(-1), 1)
    }
}

@MainActor
final class ScrollPresenterTests: XCTestCase {
    private let rex = FakeRex(), toaster = Toaster()

    private func pane() -> PresenterTester<PanePresenter> {
        rex.snapshot = work
        rex.link = .connected("x")
        return PresenterTester { [rex, toaster] in PanePresenter(key: Pane(terminalId: "b1"), rex: rex, toaster: toaster, copier: Copier(), sender: TerminalSender(rex: rex, toaster: toaster)) }
    }

    /// A screen of a program: lines `first` to `first + 19` of a long text, above a line that does not move.
    private func page(_ first: Int) -> String { ((first ..< first + 20).map { "line \($0)" } + ["> "]).joined(separator: "\n") }

    private func history() async throws -> PresenterTester<PanePresenter> {
        rex.terminalModes["b1"] = agentModes
        rex.screens["b1"] = page(100)
        let screen = pane()
        try await screen.state { $0.scrollsHistory && $0.rows.lines.count == 21 }
        return screen
    }

    private func rows(_ state: PaneState) -> [String] { state.rows.lines.map(\.text) }

    func testScrollingTheList_sendsNothing() async throws {
        let screen = try await history()
        screen.send(.olderClicked)
        screen.send(.newerClicked)
        screen.send(.keyClicked(TerminalKey(.pageUp)))
        try await screen.settle()
        XCTAssertEqual(rex.scrolled, [])
        XCTAssertEqual(rex.pressed, [])
        XCTAssertEqual(screen.current.command, TerminalCommand(number: 3, kind: .pageUp))
    }

    /// The program may have been scrolled back before the page was opened, where nothing was counted.
    func testLatest_turnsTheWheel_alsoWhenThePageNeverScrolled() async throws {
        let screen = try await history()
        screen.send(.latestClicked)
        try await screen.state { $0.command?.kind == .end && !$0.isJumpingToLatest }
        try await screen.settle()
        XCTAssertEqual(rex.scrolled, [500])
    }

    func testLatest_turnsOn_untilTheProgramStops() async throws {
        let screen = try await history()
        rex.screensAfterScroll = [page(200), page(300)]
        screen.send(.latestClicked)
        try await Task.sleep(for: .seconds(2))
        XCTAssertEqual(rex.scrolled, [500, 500, 500])
    }

    /// On the way to the newest text the list is short, and its top shows: seen on the Mac to end the jump at the first turn.
    func testTheTopShowingDuringLatest_asksForNothing_andTheJumpGoesOn() async throws {
        let screen = try await history()
        rex.screensAfterScroll = [page(200), page(300)]
        screen.send(.latestClicked)
        screen.send(.topReached)
        try await Task.sleep(for: .seconds(2))
        XCTAssertEqual(rex.scrolled, [500, 500, 500])
    }

    func testReachingTheTop_sendsOnePage_andPutsItAbove() async throws {
        let screen = try await history()
        rex.typingDelay = .milliseconds(50)
        rex.screensAfterScroll = [page(95)]
        screen.send(.topReached)
        screen.send(.topReached)                    // one is on its way
        try await screen.state { $0.isLoadingEarlier }
        let after = try await screen.state { !$0.isLoadingEarlier && $0.rows.lines.count == 26 }
        XCTAssertEqual(rex.scrolled, [-Scrollback.firstNotches])
        XCTAssertEqual(rows(after), (95 ..< 120).map { "line \($0)" } + ["> "])
        XCTAssertEqual(after.rowBase, -5)
        XCTAssertEqual(after.generation, 0)
        XCTAssertEqual(after.linesBack, 5)
    }

    func testAScrollThatChangesNothing_isTheStartOfTheHistory() async throws {
        let screen = try await history()
        screen.send(.topReached)
        try await screen.state { !$0.hasEarlier && !$0.isLoadingEarlier }
        screen.send(.topReached)
        try await screen.settle()
        XCTAssertEqual(rex.scrolled, [-Scrollback.firstNotches])
    }

    func testBackAtTheEnd_theProgramIsSentThere_once() async throws {
        let screen = try await history()
        rex.screensAfterScroll = [page(95), page(100)]
        screen.send(.topReached)
        try await screen.state { $0.linesBack == 5 }
        screen.send(.endReached)
        let after = try await screen.state { $0.linesBack == 0 && !$0.isJumpingToLatest }
        XCTAssertEqual(rows(after).count, 26)
        screen.send(.endReached)
        try await screen.settle()
        XCTAssertEqual(rex.scrolled, [-Scrollback.firstNotches, Scrollback.firstNotches + 50, LatestChase.batch])
    }

    func testInput_bringsTheProgramToItsEndFirst() async throws {
        let screen = try await history()
        rex.screensAfterScroll = [page(95), page(100)]
        screen.send(.topReached)
        try await screen.state { $0.linesBack == 5 }
        screen.send(.typed("x"))
        try await Task.sleep(for: .seconds(2))
        XCTAssertEqual(rex.inOrder, ["scroll -5", "scroll 55", "scroll 500", "x"])
        XCTAssertEqual(screen.current.command?.kind, .end)
    }

    func testLeavingWhileScrolledBack_sendsTheProgramToItsEnd() async throws {
        let screen = try await history()
        rex.screensAfterScroll = [page(95)]
        screen.send(.topReached)
        try await screen.state { $0.linesBack == 5 }
        screen.stop()
        try await Task.sleep(for: .milliseconds(300))
        XCTAssertEqual(rex.scrolled, [-Scrollback.firstNotches, Scrollback.firstNotches + 50])
    }

    /// The view follows the end again in a new list: a reader who had scrolled up in the shell is not at the top of the program's.
    func testAProgramThatStartsOrEnds_makesANewList() async throws {
        let screen = pane()
        rex.screens["b1"] = "$ less"
        let shell = try await screen.state { $0.rows.lines.map(\.text) == ["$ less"] }
        rex.terminalModes["b1"] = agentModes
        rex.screens["b1"] = page(100)
        let program = try await screen.state { $0.scrollsHistory && $0.rows.lines.count == 21 }
        XCTAssertGreaterThan(program.generation, shell.generation)
        rex.terminalModes["b1"] = TerminalModes()
        rex.screens["b1"] = "$ "
        let after = try await screen.state { !$0.scrollsHistory && $0.rows.lines.count == 1 }
        XCTAssertGreaterThan(after.generation, program.generation)
    }

    func testAShell_keepsItsPageKeys_andIsNotScrolled() async throws {
        let screen = pane()
        try await screen.settle()
        XCTAssertFalse(screen.current.scrollsHistory)
        screen.send(.topReached)
        screen.send(.keyClicked(TerminalKey(.pageUp)))
        try await screen.settle()
        XCTAssertEqual(rex.scrolled, [])
        XCTAssertEqual(rex.fetched, [])
        XCTAssertEqual(rex.pressed, ["PgUp"])
    }

    func testAShell_fetchesWhatIsAbove_andPutsItThere() async throws {
        rex.screens["b2"] = (50 ..< 100).map { "line \($0)" }.joined(separator: "\n")
        rex.starts["b2"] = 400
        rex.chunks[400] = TerminalScreen(plain: (1 ..< 60).map { "line \($0)" }.joined(separator: "\n"))
        rex.snapshot = work
        rex.link = .connected("x")
        let screen = PresenterTester { [rex, toaster] in PanePresenter(key: Pane(terminalId: "b2"), rex: rex, toaster: toaster, copier: Copier(), sender: TerminalSender(rex: rex, toaster: toaster)) }
        try await screen.state { $0.hasEarlier && $0.rows.lines.count == 50 }
        screen.send(.topReached)
        let after = try await screen.state { $0.rows.lines.count == 99 }
        XCTAssertEqual(rows(after), (1 ..< 100).map { "line \($0)" })
        XCTAssertEqual(after.rowBase, -49)
        XCTAssertFalse(after.hasEarlier)
        XCTAssertEqual(rex.fetched, [400])
        XCTAssertEqual(rex.scrolled, [])
    }
}
