import CorePresenter
import CorePrompts
import CoreUI
import DataRexApi
@testable import DataRexImpl
import DataServersApi
import FeaturePaneApi
@testable import FeaturePaneImpl
import XCTest

/// The question's card after an answer, the server's title, and the signs a terminal's font lacks.
@MainActor
final class PhoneTests: XCTestCase {
    private let question = "Run it?\n❯ 1. Yes\n  2. No\n"

    func testServerTitle_isTheNameOrTheHost() {
        XCTAssertEqual(SavedServer(address: "http://10.0.2.2:7777").title, "10.0.2.2")
        XCTAssertEqual(SavedServer(address: "https://rex.my-tailnet.ts.net").title, "rex.my-tailnet.ts.net")
        XCTAssertEqual(SavedServer(address: "http://[fd7a::1]:7777").title, "fd7a::1")
        XCTAssertEqual(SavedServer(address: "unix:///run/rex.sock").title, "This computer")
        XCTAssertEqual(SavedServer(address: "http://10.0.2.2:7777", name: "Studio").title, "Studio")
    }

    func testSymbols_keepOneColumnEach() {
        XCTAssertEqual(materialPlainSymbols("❯ ⎿ ✻ ✢ ✽"), "> └ ✶ + ✶")
        XCTAssertEqual(materialPlainSymbols("✓ ✗ ↑ ↓ → ← … ─ │ ╭ ╮ ╰ ╯"), "✓ ✗ ↑ ↓ → ← … ─ │ ╭ ╮ ╰ ╯")
    }

    func testAsking_isTheSameWhereverThePointerStands_andNotWithOtherLinesAbove() {
        let first = Prompt(in: "rm a\nRun it?\n❯ 1. Yes\n  2. No")!
        XCTAssertTrue(first.isSameAsking(as: Prompt(in: "rm a\nRun it?\n  1. Yes\n❯ 2. No")!))
        XCTAssertFalse(first.isSameAsking(as: Prompt(in: "rm b\nRun it?\n❯ 1. Yes\n  2. No")!))
    }

    func testCard_goesWithTheAnswer_andComesBackForANewAsking() {
        let sender = TerminalSender(rex: FakeRex(), toaster: Toaster())
        let asked = Prompt(in: question)!
        XCTAssertNotNil(sender.unanswered(asked, of: "b1"))
        sender.answered(asked, on: TerminalScreen(vt: question.replacingOccurrences(of: "\n", with: "\r\n")), of: "b1")
        XCTAssertNil(sender.unanswered(asked, of: "b1"))
        sender.saw(TerminalScreen(vt: question.replacingOccurrences(of: "\n", with: "\r\n") + "1"), of: "b1")
        XCTAssertNil(sender.unanswered(asked, of: "b1"))
        sender.saw(TerminalScreen(vt: "done"), of: "b1")
        XCTAssertNotNil(sender.unanswered(asked, of: "b1"))
    }
}
