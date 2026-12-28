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

/// What Claude Code really draws (seen 2026-12-27): the question behind a bar and wrapped, an explanation under each answer.
final class PromptWholeQuestionTests: XCTestCase {
    func testWrappedQuestionIsWholeWithItsHeadingAndExplanations() throws {
        let screen = """
        ❯ Ask me about fruit.

        ────────────────────────────────────────────────────────────────────────────────
          Ask  Fruit   Size   Submit

          │ Which fruit should the long-named example program print when it starts up
          │ for the very first time on a new machine?
          ❯ 1. Apple
               Print Apple on first startup.
            2. Banana
               Print Banana on first startup.
            3. Cherry
               Print Cherry on first startup.
            4. Type something else

          ↑/↓ to navigate · ←/→ to switch · enter to select · esc to cancel
        """
        let prompt = try XCTUnwrap(Prompt(in: screen))
        XCTAssertEqual(prompt.question, "Which fruit should the long-named example program print when it starts up for the very first time on a new machine?")
        XCTAssertEqual(prompt.context, ["Ask  Fruit   Size   Submit"])
        XCTAssertEqual(prompt.options.map(\.text), ["Apple", "Banana", "Cherry", "Type something else"])
        XCTAssertEqual(prompt.options.map(\.detail), ["Print Apple on first startup.", "Print Banana on first startup.", "Print Cherry on first startup.", ""])
    }

    func testPermissionSaysWhatItIsFor() throws {
        let screen = """
        ⏺ I'll remove the build folder.

        ────────────────────────────────────────
         Bash command

           rm -rf build
           Remove the build folder

         Do you want to proceed?
         ❯ 1. Yes
           2. No, and tell Claude what to do differently (esc)
        """
        let prompt = try XCTUnwrap(Prompt(in: screen))
        XCTAssertEqual(prompt.question, "Do you want to proceed?")
        XCTAssertEqual(prompt.context, ["Bash command", "rm -rf build", "Remove the build folder"])
        XCTAssertEqual(prompt.questionWithContext, "Bash command\nrm -rf build\nRemove the build folder\n\nDo you want to proceed?")
    }

    func testTalkBeforeAQuestionWithoutALineOverItIsNotItsContext() throws {
        let prompt = try XCTUnwrap(Prompt(in: "some output\n\nDo you want to proceed?\n❯ 1. Yes\n  2. No"))
        XCTAssertEqual(prompt.question, "Do you want to proceed?")
        XCTAssertEqual(prompt.context, [])
    }
}

/// Questions without numbers: a menu the arrow keys move in, and a typed yes or no.
final class PromptWithoutNumbersTests: XCTestCase {
    func testArrowMenuIsAnsweredWithArrowsAndEnter() throws {
        let screen = """
        ────────────────────────────────────────
         Trust this folder?

         /private/tmp/qtest

         Files here can run code without asking. Learn more

         ❯ No, exit
           Yes, I trust this folder

         enter to confirm · esc to cancel
        """
        let prompt = try XCTUnwrap(Prompt(in: screen))
        XCTAssertEqual(prompt.options.map(\.text), ["No, exit", "Yes, I trust this folder"])
        XCTAssertEqual(prompt.options.map(\.isPointed), [true, false])
        XCTAssertEqual(prompt.options.map(\.typed), ["\r", "\u{1B}[B\r"])
        XCTAssertEqual(prompt.question, "Files here can run code without asking. Learn more")
        XCTAssertEqual(prompt.context, ["Trust this folder?", "/private/tmp/qtest"])
    }

    func testPointerOnALaterAnswerGoesUp() throws {
        let prompt = try XCTUnwrap(Prompt(in: "Pick a theme\n\n  Dark\n  Light\n❯ System\n\n↑/↓ to navigate · enter to select"))
        XCTAssertEqual(prompt.options.map(\.typed), ["\u{1B}[A\u{1B}[A\r", "\u{1B}[A\r", "\r"])
    }

    func testAShellPromptIsNoMenu() {
        XCTAssertNil(Prompt(in: "file1\nfile2\n\nsome output\nmore output\n❯ git status"))
        XCTAssertNil(Prompt(in: "one\n\ntwo\nthree\n> ls -la\n"))
    }

    func testYesOrNoOnTheLastLine() throws {
        let prompt = try XCTUnwrap(Prompt(in: "$ rm -i notes.txt\nOverwrite notes.txt? [y/N] "))
        XCTAssertEqual(prompt.question, "Overwrite notes.txt?")
        XCTAssertEqual(prompt.options.map(\.text), ["Yes", "No"])
        XCTAssertEqual(prompt.options.map(\.typed), ["y\r", "n\r"])
        XCTAssertEqual(prompt.options.map(\.isPointed), [false, true])
        XCTAssertEqual(try XCTUnwrap(Prompt(in: "Continue (yes/no)?")).options.map(\.typed), ["yes\r", "no\r"])
        XCTAssertNil(Prompt(in: "Continue? [y/N]\nn\n$ "))
    }

    func testNumberedAnswersStillTypeTheirDigit() throws {
        XCTAssertEqual(try XCTUnwrap(Prompt(in: "Pick one\n❯ 1. Yes\n  2. No")).options.map(\.typed), ["1", "2"])
    }
}
