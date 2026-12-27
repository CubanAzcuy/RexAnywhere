import CorePresenter
import CoreRex
import CoreUI
import DataRexApi
@testable import DataRexImpl
import FeaturePaneApi
@testable import FeaturePaneImpl
import XCTest

@MainActor
final class TypingTests: XCTestCase {
    private let rex = FakeRex(), toaster = Toaster()

    private func pane() -> PresenterTester<PanePresenter> {
        rex.snapshot = work
        rex.link = .connected("x")
        return PresenterTester { [rex, toaster] in PanePresenter(key: Pane(terminalId: "b2"), rex: rex, toaster: toaster, copier: Copier(), sender: TerminalSender(rex: rex, toaster: toaster)) }
    }

    func testTyping_arrivesWholeAndInOrder_withKeysBetween() async throws {
        rex.typingDelay = .milliseconds(20)
        let screen = pane()
        let line = "echo the quick brown fox jumps over the lazy dog 0123456789"
        for character in line { screen.send(.typed(String(character))) }
        screen.send(.keyClicked(TerminalKey(.enter)))
        screen.send(.typed("ls"))
        try await screen.state { !$0.isSending }
        try await screen.settle()
        let enter = TerminalKey(.enter).label
        XCTAssertEqual(rex.inOrder.joined(), line + enter + "ls")
        XCTAssertLessThan(rex.typed.count, line.count)          // what waited went together
        XCTAssertEqual(rex.sent, [])
    }

    func testTheSameKeyTwice_isPressedTwice() async throws {
        let screen = pane()
        screen.send(.keyClicked(TerminalKey(.up)))
        try await screen.state { !$0.isSending }
        try await screen.settle()
        screen.send(.keyClicked(TerminalKey(.up)))
        try await screen.settle()
        XCTAssertEqual(rex.pressed, ["↑", "↑"])
    }

    func testPasting_addsNoEnter() async throws {
        let screen = pane()
        screen.send(.pasted("two\nlines"))
        try await screen.settle()
        XCTAssertEqual(rex.pasted, ["two\nlines"])
        XCTAssertEqual(rex.sent, [])
        XCTAssertEqual(rex.pressed, [])
    }

    func testTypingThatFails_dropsWhatWasToFollow() async throws {
        rex.typingDelay = .milliseconds(20)
        rex.failure = RexFailure(code: "not_found", message: "block not found", status: 404)
        let screen = pane()
        screen.send(.typed("a"))
        screen.send(.keyClicked(TerminalKey(.enter)))
        try await screen.state { !$0.isSending }
        try await screen.settle()
        XCTAssertEqual(rex.pressed, [])
    }

    func testPalette_isReadFromTheSequences() {
        let screen = TerminalScreen(vt: "\u{1B}]4;1;rgb:d9/70/7c\u{1B}\\\u{1B}]4;16;rgb:0e/14/1b\u{07}\u{1B}]4;231;rgb:c9/d4/de\u{1B}\\\u{1B}[31mred\u{1B}[m")
        XCTAssertEqual(screen.text, "red")
        XCTAssertEqual(TerminalColor.palette(1).hex(in: screen.palette), 0xD9707C)
        XCTAssertEqual(TerminalColor.palette(2).hex(in: screen.palette), TerminalColor.palette(2).hex)
        XCTAssertEqual(screen.palette?.groundColor, 0x0E141B)
        XCTAssertEqual(screen.palette?.textColor, 0xC9D4DE)
        XCTAssertEqual(screen.last(1).palette, screen.palette)
    }

    func testPalette_defaultColoursWhenGiven_andNoneWhenNot() {
        let screen = TerminalScreen(vt: "\u{1B}]10;#ffffff\u{07}\u{1B}]11;rgb:0000/1111/ffff\u{07}x")
        XCTAssertEqual(screen.palette?.textColor, 0xFFFFFF)
        XCTAssertEqual(screen.palette?.groundColor, 0x0011FF)
        XCTAssertNil(TerminalScreen(vt: "\u{1B}]0;title\u{07}x").palette)
    }

    func testPalette_ofATerminalWithoutAThemeIsLeftOut() {
        let stock = "\u{1B}]4;1;rgb:cc/66/66\u{07}\u{1B}]4;16;rgb:00/00/00\u{07}\u{1B}]4;231;rgb:ff/ff/ff\u{07}x"
        XCTAssertNil(TerminalScreen(vt: stock).palette)
    }

    func testInk_keepsAThemesColourOnItsGround() {
        let ink = terminalInk(foreground: 0x4F6272, background: nil, isDim: false, isInverse: false, screenText: 0xC9D4DE, screenGround: 0x0E141B, keeping: 1.6)
        XCTAssertEqual(ink.foreground, 0x4F6272)
        let inverse = terminalInk(foreground: nil, background: nil, isDim: false, isInverse: true, screenText: 0xC9D4DE, screenGround: 0x0E141B, keeping: 1.6)
        XCTAssertEqual(inverse, TerminalInk(foreground: 0x0E141B, background: 0xC9D4DE))
    }
}
