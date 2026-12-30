import CoreRex
import FeaturePaneImpl
import CoreUI
import XCTest

final class MaterialTerminalTests: XCTestCase {
    func testEveryPaletteColourCanBeReadOnTheTerminalsDark() {
        for number in 0 ... 255 {
            let colors = materialColors(TerminalStyle(foreground: .palette(UInt8(number))))
            XCTAssertGreaterThanOrEqual(materialContrast(colors.foreground, materialTerminalBackground), 4.5, "palette \(number)")
        }
    }

    func testAColourThatCanBeReadStays() {
        XCTAssertEqual(materialReadable(0xE6E6E6, on: materialTerminalBackground), 0xE6E6E6)
    }

    func testInverseSwapsAndStaysReadable() {
        let colors = materialColors(TerminalStyle(isInverse: true))
        XCTAssertEqual(colors.background, materialTerminalText)
        XCTAssertGreaterThanOrEqual(materialContrast(colors.foreground, materialTerminalText), 4.5)
    }

    func testDimIsNeverFaint() {
        XCTAssertGreaterThanOrEqual(materialColors(TerminalStyle(isDim: true)).opacity, 0.6)
    }

    func testFitShortensPaddingAndRulesButNotWords() {
        let padded = TerminalScreen(lines: [TerminalLine([TerminalRun("> hello"), TerminalRun(String(repeating: " ", count: 80), TerminalStyle(background: .palette(8)))])])
        XCTAssertEqual(materialFit(padded, columns: 30).lines[0].text.count, 30)

        let rule = materialFit(TerminalScreen(plain: "╭" + String(repeating: "─", count: 90) + "╮"), columns: 40).lines[0].text
        XCTAssertEqual(rule.count, 40)
        XCTAssertEqual(rule.first, "╭")
        XCTAssertEqual(rule.last, "╮")

        let box = materialFit(TerminalScreen(plain: "│ Welcome" + String(repeating: " ", count: 60) + "│"), columns: 30).lines[0].text
        XCTAssertEqual(box.count, 30)
        XCTAssertTrue(box.hasPrefix("│ Welcome ") && box.hasSuffix("│"))

        let words = "one two three four five six seven eight nine ten"
        XCTAssertEqual(materialFit(TerminalScreen(plain: words), columns: 20).lines[0].text, words)
    }

    func testEmojiSignsAreAskedForAsText() {
        XCTAssertEqual(materialPlainSymbols("✳ go ⚠"), "✶ go ⚠\u{FE0E}")
        XCTAssertEqual(materialPlainSymbols("⏺ ⏵⏵"), "● ▸▸")
        XCTAssertEqual(materialPlainSymbols("plain"), "plain")
    }

    func testArrowsStandEachInACellOfTheirOwn() {
        XCTAssertEqual(materialCellPieces("a →← b"), ["a ", "→", "←", " b"])
        XCTAssertEqual(materialCellPieces("plain"), ["plain"])
        for advance in [4.0, 7.8, 13.0] {
            let fit = materialCellFit(advance: advance, cell: 7.8)
            XCTAssertEqual(advance * fit.scaleX + fit.spacing, 7.8, accuracy: 0.0001, "the columns stay")
            XCTAssertLessThan(advance * fit.scaleX, 7.8 * 0.85, "air at the sides")
        }
    }

    func testKeyRowStartsWithWhatAgentsAskFor() {
        let row = materialKeyRow(PaneState.usualKeys)
        XCTAssertEqual(row.prefix(9).map(materialKeyLabel), ["Esc", "Tab", "Ctrl-C", "Ctrl-D", "←", "↓", "↑", "→", "Enter"])
        XCTAssertEqual(Set(row), Set(PaneState.usualKeys))
    }

    func testKeyGridHasEveryKeyAndTheArrowsTogether() {
        let grid = materialKeyGrid(PaneState.usualKeys)
        XCTAssertTrue(grid.allSatisfy { $0.count == 5 })
        XCTAssertEqual(Set(grid.flatMap { $0 }.compactMap { $0 }), Set(PaneState.usualKeys))
        XCTAssertEqual(grid[0][2], TerminalKey(.up))
        XCTAssertEqual([grid[1][1], grid[1][2], grid[1][3]], [TerminalKey(.left), TerminalKey(.down), TerminalKey(.right)])
    }

    func testALateEchoIsNotWrittenBackIntoTheField() {
        var echoes = MaterialEchoes()
        for text in ["f", "fr", "fro", "from"] { echoes.tell(text) }
        XCTAssertFalse(echoes.isNews("fr"))
        XCTAssertFalse(echoes.isNews("from"))
        XCTAssertTrue(echoes.isNews(""), "cleared after sending")
        XCTAssertTrue(echoes.isNews("claude"), "a chip")
    }
}
