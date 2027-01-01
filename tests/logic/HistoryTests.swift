import DataRexApi
@testable import FeaturePaneImpl
import XCTest

/// A full-screen program that keeps its history: a header, a window on a long text, and a footer below it.
private struct Program {
    var text = (1 ... 200).map { "text \($0)" }
    var header: [String] = []
    var footer = ["────", "> ", "────"]
    var height = 20
    var region: Int { height - header.count - footer.count }

    /// The screen with `back` lines below the window.
    func screen(back: Int = 0) -> TerminalScreen {
        let end = max(region, text.count - back), window = text[max(0, end - region) ..< min(end, text.count)]
        return plain(header + window + footer)
    }
    func rows(from first: Int) -> [String] { Array(text[(first - 1)...]) + footer }
}

private func plain(_ lines: [String]) -> TerminalScreen { TerminalScreen(lines: lines.map { TerminalLine($0.isEmpty ? [] : [TerminalRun($0)]) }) }
private func rows(_ history: HistoryLines) -> [String] { history.rows.lines.map(\.text) }

private func started(_ screen: TerminalScreen) -> HistoryLines { HistoryLines().restarted(screen) }

final class HistoryStitchTests: XCTestCase {
    func testTwoScrollsUpAndOneDown_keepEveryRowOnce() throws {
        let program = Program()
        var history = started(program.screen())
        history = try XCTUnwrap(history.taking(program.screen(back: 7), isAtEnd: false))
        history = try XCTUnwrap(history.taking(program.screen(back: 16), isAtEnd: false))
        XCTAssertEqual(rows(history), program.rows(from: 200 - 16 - 17 + 1))
        XCTAssertEqual(history.base, -16)
        XCTAssertEqual(history.linesBack, 16)
        history = try XCTUnwrap(history.taking(program.screen(back: 10), isAtEnd: false))
        XCTAssertEqual(rows(history), program.rows(from: 168))
        XCTAssertEqual(history.linesBack, 10)
        XCTAssertEqual(history.generation, 0)
    }

    func testHeaderAndFooter_stayOutOfWhatScrolls() throws {
        let program = Program(header: ["title"], footer: ["status"])
        var history = started(program.screen())
        history = try XCTUnwrap(history.taking(program.screen(back: 5), isAtEnd: false))
        XCTAssertEqual(history.header.map(\.text), ["title"])
        XCTAssertEqual(history.footer.map(\.text), ["status"])
        XCTAssertEqual(rows(history), program.rows(from: 200 - 5 - 18 + 1))
    }

    func testBlankRows_areKept() throws {
        var program = Program()
        program.text = (1 ... 200).map { $0 % 4 == 0 ? "" : "text \($0)" }
        var history = started(program.screen())
        for back in [8, 16, 24] { history = try XCTUnwrap(history.taking(program.screen(back: back), isAtEnd: false)) }
        XCTAssertEqual(rows(history), program.rows(from: 200 - 24 - 17 + 1))
    }

    func testAHintThatComesWithTheFirstScroll_doesNotDoubleARow() throws {
        let program = Program()
        var later = program.screen(back: 6)
        later.lines[later.lines.count - 4] = TerminalLine([TerminalRun("jump to bottom")])
        var history = started(program.screen())
        history = try XCTUnwrap(history.taking(later, isAtEnd: false))
        XCTAssertEqual(rows(history), (178 ... 200).map { "text \($0)" } + ["────", "> ", "────"])
    }

    func testARowKeptAtTheTopWhileScrolledBack_doesNotReplaceText() throws {
        let program = Program()
        var history = started(program.screen())
        for back in [8, 16, 24, 32] { history = try XCTUnwrap(history.taking(asked(program.screen(back: back)), isAtEnd: false)) }
        history = try XCTUnwrap(history.taking(program.screen(), isAtEnd: true))
        // The last screen's own first row is the only one that is hidden, at the top of the list.
        XCTAssertEqual(Array(rows(history).dropFirst()), Array(program.rows(from: 200 - 32 - 17 + 1).dropFirst()))
    }

    private func asked(_ screen: TerminalScreen) -> TerminalScreen {
        var screen = screen
        screen.lines[0] = TerminalLine([TerminalRun("> the question")])
        return screen
    }

    func testAtTheEnd_newTextIsAppended_andASpinnerIsReplaced() throws {
        var program = Program()
        program.text = (1 ... 30).map { "text \($0)" } + ["working |"]
        var history = started(program.screen())
        program.text[30] = "working /"
        history = try XCTUnwrap(history.taking(program.screen(), isAtEnd: true))
        XCTAssertEqual(rows(history).filter { $0.hasPrefix("working") }, ["working /"])
        program.text.removeLast()
        program.text += ["text 31", "text 32", "text 33", "working -"]
        history = try XCTUnwrap(history.taking(program.screen(), isAtEnd: true))
        XCTAssertEqual(rows(history), (15 ... 33).map { "text \($0)" } + ["working -"] + program.footer)
    }

    func testAJumpToTheEnd_isFoundInTheList() throws {
        let program = Program()
        var history = started(program.screen())
        for back in [9, 18, 27, 36] { history = try XCTUnwrap(history.taking(program.screen(back: back), isAtEnd: false)) }
        history = try XCTUnwrap(history.taking(program.screen(), isAtEnd: true))
        XCTAssertEqual(rows(history), program.rows(from: 200 - 36 - 17 + 1))
        XCTAssertEqual(history.linesBack, 0)
    }

    func testNothingInCommon_isNotPlaced() {
        let history = started(Program().screen())
        XCTAssertNil(history.taking(plain((1 ... 20).map { "other \($0)" }), isAtEnd: true))
        XCTAssertNil(history.taking(plain([]), isAtEnd: true))
        let again = history.restarted(plain(["other"]))
        XCTAssertEqual(rows(again), ["other"])
        XCTAssertEqual(again.generation, 1)
    }

    func testAScreenOfAnotherHeight_isStillPlaced_whenItsTextIs() throws {
        var program = Program()
        let history = started(program.screen())
        program.height = 16
        let smaller = try XCTUnwrap(history.taking(program.screen(), isAtEnd: true))
        XCTAssertEqual(rows(smaller).suffix(4), ["text 200", "────", "> ", "────"])
        XCTAssertEqual(rows(smaller).filter { $0 == "text 199" }.count, 1)
    }

    func testTheListHasACap() throws {
        var program = Program()
        program.text = (1 ... 6000).map { "text \($0)" }
        var history = started(program.screen())
        for back in stride(from: 10, through: 5500, by: 10) { history = try XCTUnwrap(history.taking(program.screen(back: back), isAtEnd: false)) }
        XCTAssertEqual(history.lines.count, HistoryLines.most)
        XCTAssertEqual(history.lines.first?.text, "text \(6000 - 5500 - 17 + 1)")
    }
}

final class ShellHistoryTests: XCTestCase {
    private func text(_ range: ClosedRange<Int>, start: Int = 0) -> TerminalScreen {
        var screen = plain(range.map { "line \($0)" })
        screen.start = start
        return screen
    }

    func testNewOutput_isAppended_toWhatWasFetched() {
        var history = started(text(100 ... 200, start: 900))
        history = history.prepending(text(40 ... 120, start: 300))
        XCTAssertEqual(rows(history), (40 ... 200).map { "line \($0)" })
        XCTAssertEqual(history.base, -60)
        XCTAssertEqual(history.start, 300)
        history = history.takingTail(text(150 ... 260, start: 1500))
        XCTAssertEqual(rows(history), (40 ... 260).map { "line \($0)" })
        XCTAssertEqual(history.start, 300)
        XCTAssertEqual(history.generation, 0)
        history = history.prepending(text(1 ... 60))
        XCTAssertEqual(rows(history), (1 ... 260).map { "line \($0)" })
        XCTAssertTrue(history.isFull)
    }

    func testAChunkThatDoesNotFit_endsTheFetching() {
        let history = started(text(100 ... 200, start: 900)).prepending(plain((1 ... 9).map { "else \($0)" }))
        XCTAssertEqual(rows(history), (100 ... 200).map { "line \($0)" })
        XCTAssertTrue(history.isFull)
    }

    func testATextThatIsReadWhole_isTheList_alsoWhenItsOnlyLineChanged() {
        let history = started(plain(["$ "])).takingTail(plain(["$ ls", "a", "$ "]))
        XCTAssertEqual(rows(history), ["$ ls", "a", "$ "])
        XCTAssertEqual(history.takingTail(plain(["$ "])).generation, 0)
    }

    func testAtTheCap_theOldestGo_whileTheReaderIsAtTheEnd() {
        let history = started(text(1 ... 5000)).takingTail(text(4000 ... 5200, start: 900))
        XCTAssertEqual(history.lines.count, HistoryLines.most)
        XCTAssertEqual(history.lines.first?.text, "line 201")
        XCTAssertEqual(history.base, 200)
    }

    func testAtTheCap_noRowGoes_whileTheReaderIsAway_andTheOldestGo_onceTheyAreBack() {
        let held = started(text(1 ... 5000)).held(true).takingTail(text(4000 ... 5200, start: 900))
        XCTAssertEqual(rows(held), (1 ... 5200).map { "line \($0)" })
        XCTAssertEqual(held.base, 0)
        let back = held.held(false)
        XCTAssertEqual(rows(back), (201 ... 5200).map { "line \($0)" })
        XCTAssertEqual(back.base, 200)
    }

    func testAReaderWhoStaysAway_hasALimitToo() {
        let history = started(text(1 ... 5000)).held(true).takingTail(text(4000 ... 20100, start: 900))
        XCTAssertEqual(history.lines.count, HistoryLines.mostHeld)
        XCTAssertEqual(history.lines.first?.text, "line 101")
        XCTAssertEqual(history.base, 100)
    }

    func testAClearedTerminal_startsAgain() {
        let history = started(text(1 ... 200, start: 900)).takingTail(plain(["$ "]))
        XCTAssertEqual(rows(history), ["$ "])
        XCTAssertEqual(history.generation, 1)
    }
}

/// A program without mouse reporting, such as vim, hears the wheel as arrow keys: they move its cursor to the top before its text moves.
final class ScrollbackArrowTests: XCTestCase {
    private func looks(byArrows: Bool) -> (notches: Int, reachedStart: Bool) {
        let screen = plain((1 ... 20).map { "row \($0)" })
        var scrollback = Scrollback().readingProgram(screen, isAtEnd: true).asking(byArrows: byArrows)
        var notches = scrollback.notches
        for _ in 1 ... 40 where scrollback.isLoading {
            scrollback = scrollback.readingProgram(screen, isAtEnd: false)
            notches += scrollback.notches
        }
        return (notches, scrollback.reachedStart)
    }

    func testAScreenThatStays_isNotTheStart_beforeTheCursorCouldReachTheTop() {
        let arrows = looks(byArrows: true)
        XCTAssertTrue(arrows.reachedStart)
        XCTAssertGreaterThan(arrows.notches, 20)
    }

    func testAWheelThatMovesNothing_isTheStart() {
        let wheel = looks(byArrows: false)
        XCTAssertTrue(wheel.reachedStart)
        XCTAssertEqual(wheel.notches, Scrollback.firstNotches)
    }
}

/// The way to the newest text: on until two reads in a row show the same place, within a limit, and no further once the person scrolls.
final class LatestChaseTests: XCTestCase {
    private func page(_ first: Int, spinner: String = "-") -> TerminalScreen { plain((first ..< first + 20).map { "row \($0)" } + [spinner]) }

    func testItGoesOn_whileTheScreenMoves_andStops_whenTwoReadsShowTheSamePlace() {
        var chase = LatestChase(first: 55, before: page(1), byArrows: false)
        XCTAssertEqual(chase.next(page(40), isScrolledAgain: false, isInputWaiting: false), LatestChase.batch)
        XCTAssertEqual(chase.next(page(400), isScrolledAgain: false, isInputWaiting: false), LatestChase.batch)
        XCTAssertEqual(chase.next(page(400, spinner: "|"), isScrolledAgain: false, isInputWaiting: false), 0)
        XCTAssertNil(chase.next(page(400, spinner: "/"), isScrolledAgain: false, isInputWaiting: false))
    }

    private func total(isInputWaiting: Bool) -> Int {
        var chase = LatestChase(first: 500, before: page(1), byArrows: false), sent = 500
        for turn in 1 ... 100 {
            guard let more = chase.next(page(turn * 100), isScrolledAgain: false, isInputWaiting: isInputWaiting) else { return sent }
            sent += more
        }
        return .max
    }

    func testAScreenThatNeverRests_isLeftAtTheLimit() {
        XCTAssertEqual(total(isInputWaiting: false), LatestChase.most)
        XCTAssertEqual(total(isInputWaiting: true), LatestChase.mostWhileInputWaits)
    }

    func testAScroll_endsIt() {
        var chase = LatestChase(first: 55, before: page(1), byArrows: false)
        XCTAssertNil(chase.next(page(40), isScrolledAgain: true, isInputWaiting: false))
    }

    func testArrows_areSentPastTheScreensHeight_beforeAScreenThatStaysIsTheEnd() {
        var chase = LatestChase(first: 5, before: page(1), byArrows: true)
        XCTAssertEqual(chase.next(page(1), isScrolledAgain: false, isInputWaiting: false), 0)
        XCTAssertEqual(chase.next(page(1), isScrolledAgain: false, isInputWaiting: false), LatestChase.batch)
        XCTAssertEqual(chase.next(page(1), isScrolledAgain: false, isInputWaiting: false), 0)
        XCTAssertNil(chase.next(page(1), isScrolledAgain: false, isInputWaiting: false))
    }
}

/// `seq 1 400 | less +G` in a terminal of 24 rows, as on the phone that said "44 back" while the list ended in "(END)".
final class LessAtItsEndTests: XCTestCase {
    private func less(back: Int) -> TerminalScreen {
        plain((400 - back - 22 ... 400 - back).map { "\($0)" } + [back == 0 ? "(END)" : ":"])
    }

    func testReadingAlone_leavesNothingBack_inWhateverOrderTheScreensCome() {
        let shell = plain(["$ seq 1 400 | less --mouse +G"])
        // The modes can be late, so that the shell's screen is still read as the program's.
        for before in [[], [shell], [plain([])], [plain((1 ... 23).map { "\($0)" } + [":"])]] {
            var scrollback = Scrollback()
            for screen in before + [less(back: 0), less(back: 0)] { scrollback = scrollback.readingProgram(screen, isAtEnd: true) }
            XCTAssertEqual(scrollback.history.linesBack, 0)
        }
    }

    func testThreeMoreAsksForEarlierRows_are44Back_andTheListStillEndsInEnd() {
        var scrollback = Scrollback().readingProgram(less(back: 0), isAtEnd: true), back = 0, asked: [Int] = []
        for _ in 1 ... 4 {
            scrollback = scrollback.asking()
            asked.append(scrollback.notches)
            // The mouse wheel moves less by one line a notch.
            back += scrollback.notches
            scrollback = scrollback.readingProgram(less(back: back), isAtEnd: false)
        }
        XCTAssertEqual(asked, [Scrollback.firstNotches, 13, 13, 13])
        XCTAssertEqual(scrollback.history.linesBack, 44)
        XCTAssertEqual(rows(scrollback.history).suffix(2), ["400", "(END)"])
    }
}
