import CorePrompts
import CorePresenter
import CoreRex
import DataRexApi
import FeaturePaneApi
@testable import FeaturePaneImpl
import XCTest

/// An answered question's card: when it may come back, and what a yes or no sends.
@MainActor
final class AnswerTests: XCTestCase {
    private let rex = FakeRex(), toaster = Toaster()
    private lazy var sender = TerminalSender(rex: rex, toaster: toaster)
    private var clock: TimeInterval = 100
    private let question = "Do you want to proceed?\n❯ 1. Yes\n  2. No"

    override func setUp() async throws {
        rex.snapshot = work
        rex.link = .connected("x")
        sender.now = { [unowned self] in clock }
    }

    private func pane() -> PresenterTester<PanePresenter> {
        PresenterTester { [rex, toaster, sender] in PanePresenter(key: Pane(terminalId: "b2"), rex: rex, toaster: toaster, copier: Copier(), sender: sender) }
    }

    func testTheSameQuestionStillThere_comesBackAfterFourSeconds() throws {
        let prompt = try XCTUnwrap(Prompt(in: question)), screen = TerminalScreen(plain: question)
        sender.answered(prompt, on: screen, of: "b2")
        clock += 3.9
        sender.saw(screen, of: "b2")
        XCTAssertNil(sender.unanswered(prompt, of: "b2"))
        clock += 0.2
        sender.saw(screen, of: "b2")
        XCTAssertNotNil(sender.unanswered(prompt, of: "b2"))
    }

    func testAnAnswerThatDidNotArrive_bringsTheCardBackOnlyOnce() throws {
        let prompt = try XCTUnwrap(Prompt(in: question)), screen = TerminalScreen(plain: question)
        sender.answered(prompt, on: screen, of: "b2")
        clock += 5
        sender.saw(screen, of: "b2")
        XCTAssertNotNil(sender.unanswered(prompt, of: "b2"))
        sender.answered(prompt, on: screen, of: "b2")
        XCTAssertNil(sender.unanswered(prompt, of: "b2"))
        clock += 60
        sender.saw(screen, of: "b2")
        XCTAssertNil(sender.unanswered(prompt, of: "b2"))
        // The question has left the screen: the same words later are a new asking, with its one return.
        sender.saw(TerminalScreen(plain: "done"), of: "b2")
        XCTAssertNotNil(sender.unanswered(prompt, of: "b2"))
        sender.answered(prompt, on: screen, of: "b2")
        clock += 5
        sender.saw(screen, of: "b2")
        XCTAssertNotNil(sender.unanswered(prompt, of: "b2"))
    }

    func testAScreenThatChangedAfterTheAnswer_keepsTheCardAway() throws {
        let prompt = try XCTUnwrap(Prompt(in: question)), screen = TerminalScreen(plain: question)
        sender.answered(prompt, on: screen, of: "b2")
        clock += 60
        sender.saw(TerminalScreen(plain: question + "\n1"), of: "b2")
        XCTAssertNil(sender.unanswered(prompt, of: "b2"))
    }

    func testAScreenThatDoesNotChange_isStillLookedAt() async throws {
        rex.screens["b2"] = question
        let screen = pane()
        let asked = try await screen.state { $0.prompt != nil }
        screen.send(.optionClicked(try XCTUnwrap(asked.prompt?.options.first)))
        try await screen.state { $0.prompt == nil }
        clock += 5
        try await screen.state { $0.prompt != nil }
    }

    private func answerNo(to asked: String) async throws {
        rex.screens["b2"] = asked
        let screen = pane()
        let state = try await screen.state { $0.prompt != nil }
        screen.send(.optionClicked(try XCTUnwrap(state.prompt?.options.last)))
        try await Task.sleep(for: .milliseconds(900))
    }

    func testAProgramThatReadsLines_getsTheLetterAndEnter() async throws {
        try await answerNo(to: "Overwrite? [y/N] ")
        XCTAssertEqual(rex.typed, ["n\r"])
        XCTAssertEqual(rex.pressed, [])
    }

    func testAProgramThatReadsOneKey_getsTheLetterAlone() async throws {
        rex.takesLines = false
        rex.screenAfterTyping = "Overwrite? [y/N] n\nkept"
        try await answerNo(to: "Overwrite? [y/N] ")
        XCTAssertEqual(rex.typed, ["n"])
        XCTAssertEqual(rex.pressed, [])
    }

    func testAProgramThatEditsTheLineItself_getsEnterOnceTheLetterStandsThere() async throws {
        rex.takesLines = false
        rex.screenAfterTyping = "Overwrite? [y/N] n"
        try await answerNo(to: "Overwrite? [y/N] ")
        XCTAssertEqual(rex.typed, ["n"])
        XCTAssertEqual(rex.pressed.count, 1)
    }
}
