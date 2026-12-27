import CorePrompts
import XCTest

final class PromptTests: XCTestCase {
    func testAPermissionQuestion_becomesItsAnswers() throws {
        let screen = """
        ⏺ Bash(rm -rf build)
        ╭──────────────────────────────────────────────╮
        │ Bash command                                 │
        │                                              │
        │   rm -rf build                               │
        │                                              │
        │ Do you want to proceed?                      │
        │ ❯ 1. Yes                                     │
        │   2. Yes, and don't ask again this session   │
        │   3. No, and tell Claude what to do (esc)    │
        ╰──────────────────────────────────────────────╯
        """
        let prompt = try XCTUnwrap(Prompt(in: screen))
        XCTAssertEqual(prompt.question, "Do you want to proceed?")
        XCTAssertEqual(prompt.options.map(\.number), [1, 2, 3])
        XCTAssertEqual(prompt.options[1].text, "Yes, and don't ask again this session")
        XCTAssertEqual(prompt.options.map(\.isPointed), [true, false, false])
    }

    func testAListWithoutAPointer_isOnlyAList() {
        XCTAssertNil(Prompt(in: "Steps:\n1. Build it\n2. Test it\n3. Ship it\n"))
    }

    func testAQuestionThatWasAnswered_isGone() {
        let screen = "Pick one\n❯ 1. Yes\n  2. No\n" + (1...6).map { "line \($0) of what came after" }.joined(separator: "\n")
        XCTAssertNil(Prompt(in: screen))
    }

    func testNumbersThatDontStartAtOne_areNoQuestion() {
        XCTAssertNil(Prompt(in: "❯ 2. Yes\n  3. No"))
        XCTAssertNil(Prompt(in: "$ ls\nfile.txt\n$ "))
        XCTAssertNil(Prompt(in: ""))
    }
}
