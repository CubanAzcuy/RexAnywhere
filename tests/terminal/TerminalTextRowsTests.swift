import CoreTerminalUI
import DataRexApi
import XCTest

/// A terminal's lines cut to the width of a panel.
final class TerminalTextRowsTests: XCTestCase {
    private func line(_ text: String) -> TerminalLine { TerminalLine([TerminalRun(text)]) }
    private func texts(_ rows: [[TerminalRun]]) -> [String] { rows.map { $0.map(\.text).joined() } }

    func testALongLineGoesOnInTheNextRow_andKeepsItsStyles() {
        let bold = TerminalStyle(isBold: true)
        let styled = TerminalLine([TerminalRun("abcd"), TerminalRun("efghij", bold)])
        let rows = TerminalTextRows.rows(styled, width: 6)
        XCTAssertEqual(texts(rows), ["abcdef", "ghij"])
        XCTAssertEqual(rows[0], [TerminalRun("abcd"), TerminalRun("ef", bold)])
        XCTAssertEqual(rows[1], [TerminalRun("ghij", bold)])
        XCTAssertEqual(TerminalTextRows.count(styled, width: 6), 2)
        XCTAssertEqual(texts(TerminalTextRows.rows(line(""), width: 6)), [""])
        XCTAssertEqual(TerminalTextRows.count(line(""), width: 6), 1)
    }

    func testAWideCharacterIsNotCutInHalf() {
        XCTAssertEqual(texts(TerminalTextRows.rows(line("ab日本"), width: 3)), ["ab", "日", "本"])
    }

    func testTheTailIsTheLastRows_andFurtherBackWhenAsked() {
        let lines = ["one", "two two two", "three", "four"].map(line)
        XCTAssertEqual(texts(TerminalTextRows.tail(lines, width: 4, height: 3)), ["thre", "e", "four"])
        XCTAssertEqual(texts(TerminalTextRows.tail(lines, width: 20, height: 2)), ["three", "four"])
        XCTAssertEqual(texts(TerminalTextRows.tail(lines, width: 20, height: 2, back: 1)), ["two two two", "three"])
        XCTAssertEqual(texts(TerminalTextRows.tail(lines, width: 20, height: 9)), ["one", "two two two", "three", "four"])
        XCTAssertEqual(texts(TerminalTextRows.tail(lines, width: 20, height: 2, back: 9)), [])
        XCTAssertEqual(TerminalTextRows.count(lines, width: 4), 1 + 3 + 2 + 1)
    }

    func testEmptyLinesAtTheEndAreLeftOut() {
        XCTAssertEqual(TerminalTextRows.withoutEmptyEnd(["a", "", "b", "", "  "].map(line)).map(\.text), ["a", "", "b"])
    }
}
