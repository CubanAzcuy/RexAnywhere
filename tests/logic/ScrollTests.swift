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

    func testAFullScreenProgram_isScrolled_inOrderWithKeys() async throws {
        rex.terminalModes["b1"] = agentModes
        rex.typingDelay = .milliseconds(30)
        let screen = pane()
        try await screen.state { $0.scrollsHistory }
        screen.send(.scrolled(-1))
        screen.send(.scrolled(-2))
        screen.send(.scrolled(-3))              // waits with the one before: one write
        screen.send(.keyClicked(TerminalKey("c")))
        screen.send(.scrolled(4))
        try await Task.sleep(for: .milliseconds(800))
        XCTAssertEqual(rex.inOrder, ["scroll -1", "scroll -5", "^C", "scroll 4"])
        XCTAssertFalse(screen.current.isSending)
    }

    func testScrolling_doesNotLookLikeSending() async throws {
        rex.terminalModes["b1"] = agentModes
        rex.typingDelay = .milliseconds(100)
        let screen = pane()
        try await screen.state { $0.scrollsHistory }
        screen.send(.scrolled(-1))
        try await screen.settle()
        XCTAssertFalse(screen.current.isSending)
    }

    func testPageKeys_turnTheWheelByAScreenful() async throws {
        rex.terminalModes["b1"] = agentModes
        let screen = pane()
        try await screen.state { $0.scrollsHistory }
        screen.send(.keyClicked(TerminalKey(.pageUp)))
        try await Task.sleep(for: .milliseconds(300))
        screen.send(.keyClicked(TerminalKey(.pageDown)))
        try await Task.sleep(for: .milliseconds(300))
        XCTAssertEqual(rex.scrolled, [-15, 15])
        XCTAssertEqual(rex.pressed, [])
    }

    func testAShell_keepsItsPageKeys_andIsNotScrolled() async throws {
        let screen = pane()
        try await screen.settle()
        XCTAssertFalse(screen.current.scrollsHistory)
        screen.send(.scrolled(-3))
        screen.send(.keyClicked(TerminalKey(.pageUp)))
        try await screen.settle()
        XCTAssertEqual(rex.scrolled, [])
        XCTAssertEqual(rex.pressed, ["PgUp"])
    }
}

@MainActor
final class ScrollControlTests: XCTestCase {
    private let rex = FakeRex(), toaster = Toaster()

    private func pane() async throws -> PresenterTester<PanePresenter> {
        rex.snapshot = work
        rex.link = .connected("x")
        rex.terminalModes["b1"] = agentModes
        let screen = PresenterTester { [rex, toaster] in PanePresenter(key: Pane(terminalId: "b1"), rex: rex, toaster: toaster, copier: Copier(), sender: TerminalSender(rex: rex, toaster: toaster)) }
        try await screen.state { $0.scrollsHistory }
        return screen
    }

    func testAScroll_isShownUntilTheScreenIsReadAgain() async throws {
        rex.typingDelay = .milliseconds(150)
        let screen = try await pane()
        XCTAssertNil(screen.current.scrolling)
        rex.screens["b1"] = "older text"
        screen.send(.scrolled(-1))
        try await screen.state { $0.scrolling == .older }
        try await screen.state { $0.scrolling == nil }
        XCTAssertEqual(screen.current.screen, TerminalScreen(plain: "older text"))
        screen.send(.newerClicked)
        try await screen.state { $0.scrolling == .newer }
        try await screen.state { $0.scrolling == nil }
    }

    func testAPlaceSeenBefore_isShownAtOnce_withoutLoading() async throws {
        let screen = try await pane()
        let end = screen.current.screen
        rex.screens["b1"] = "older text"
        screen.send(.olderClicked)
        try await screen.state { $0.screen == TerminalScreen(plain: "older text") && $0.scrolling == nil }
        rex.screens["b1"] = end.text
        screen.send(.newerClicked)
        try await screen.state { $0.screen == end && $0.scrolling == nil }
        screen.send(.olderClicked)                  // the server still answers with the end
        let back = try await screen.state { $0.scrolledBack == 15 }
        XCTAssertEqual(back.screen, TerminalScreen(plain: "older text"))
        XCTAssertNil(back.scrolling)
    }

    func testHowFarBack_isCounted_andInputEndsIt() async throws {
        let screen = try await pane()
        screen.send(.olderClicked)
        screen.send(.olderClicked)
        try await screen.state { $0.scrolledBack == 30 }
        screen.send(.newerClicked)
        try await screen.state { $0.scrolledBack == 15 }
        screen.send(.scrolled(40))
        try await screen.state { $0.scrolledBack == 0 }
        screen.send(.newerClicked)                  // nothing to go to
        screen.send(.scrolled(-3))
        try await screen.state { $0.scrolledBack == 3 }
        screen.send(.draftChanged("go on"))
        screen.send(.sendClicked)
        try await screen.state { $0.scrolledBack == 0 }
        screen.send(.olderClicked)
        try await screen.state { $0.scrolledBack == 15 }
        screen.send(.keyClicked(TerminalKey("c")))
        try await screen.state { $0.scrolledBack == 0 }
    }

    func testLatest_isOneLongScroll() async throws {
        let screen = try await pane()
        screen.send(.olderClicked)
        try await screen.settle()
        screen.send(.olderClicked)
        try await Task.sleep(for: .milliseconds(300))
        rex.typingDelay = .milliseconds(150)
        screen.send(.latestClicked)
        try await screen.state { $0.isJumpingToLatest && $0.scrolledBack == 0 && $0.scrolling == .newer }
        try await screen.state { !$0.isJumpingToLatest && $0.scrolling == nil }
        XCTAssertEqual(rex.scrolled, [-15, -15, 80])
    }
}

final class ScreenCacheTests: XCTestCase {
    func testAPlaceSeenBefore_isKept() {
        let cache = ScreenCache().keeping(TerminalScreen(plain: "end"), at: 0).keeping(TerminalScreen(plain: "earlier"), at: 15)
        XCTAssertEqual(cache.screen(at: 15), TerminalScreen(plain: "earlier"))
        XCTAssertEqual(cache.screen(at: 0), TerminalScreen(plain: "end"))
        XCTAssertNil(cache.screen(at: 30))
        XCTAssertEqual(cache.keeping(TerminalScreen(plain: "earlier"), at: 15), cache)
    }

    func testAPlaceThatReadsDifferently_emptiesTheRest() {
        let cache = ScreenCache().keeping(TerminalScreen(plain: "end"), at: 0).keeping(TerminalScreen(plain: "earlier"), at: 15)
        let moved = cache.keeping(TerminalScreen(plain: "new end"), at: 0)
        XCTAssertEqual(moved.screen(at: 0), TerminalScreen(plain: "new end"))
        XCTAssertNil(moved.screen(at: 15))
    }

    func testItDoesNotGrowWithoutEnd() {
        var cache = ScreenCache()
        for back in 0...ScreenCache.most { cache = cache.keeping(TerminalScreen(plain: "\(back)"), at: back) }
        XCTAssertEqual(cache.screens.count, 1)
    }
}
