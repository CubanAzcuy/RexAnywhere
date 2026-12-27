import CoreRex
@testable import DataRexImpl
import XCTest

final class TerminalScreenTests: XCTestCase {
    private func runs(_ vt: String) -> [TerminalRun] { TerminalScreen(vt: vt).lines.first?.runs ?? [] }
    private func style(_ sgr: String) -> TerminalStyle { runs("\u{1B}[\(sgr)mx").first?.style ?? .plain }

    func testAttributes_areSetAndReset() {
        XCTAssertEqual(style("1"), TerminalStyle(isBold: true))
        XCTAssertEqual(style("2"), TerminalStyle(isDim: true))
        XCTAssertEqual(style("3"), TerminalStyle(isItalic: true))
        XCTAssertEqual(style("4"), TerminalStyle(isUnderlined: true))
        XCTAssertEqual(style("4:3"), TerminalStyle(isUnderlined: true))
        XCTAssertEqual(style("7"), TerminalStyle(isInverse: true))
        XCTAssertEqual(style("9"), TerminalStyle(isStruck: true))
        XCTAssertEqual(style("1;2;3;4;7;9;22;23;24;27;29"), .plain)
        XCTAssertEqual(style("4;4:0"), .plain)
        XCTAssertEqual(style("1;31;0"), .plain)
        XCTAssertEqual(runs("\u{1B}[1ma\u{1B}[mb"), [TerminalRun("a", TerminalStyle(isBold: true)), TerminalRun("b")])
    }

    func testColours_inEveryForm() {
        XCTAssertEqual(style("31"), TerminalStyle(foreground: .palette(1)))
        XCTAssertEqual(style("97"), TerminalStyle(foreground: .palette(15)))
        XCTAssertEqual(style("42"), TerminalStyle(background: .palette(2)))
        XCTAssertEqual(style("100"), TerminalStyle(background: .palette(8)))
        XCTAssertEqual(style("31;39;41;49"), .plain)
        XCTAssertEqual(style("38;5;208;48;5;17"), TerminalStyle(foreground: .palette(208), background: .palette(17)))
        XCTAssertEqual(style("38;2;1;2;3;48;2;4;5;6;1"), TerminalStyle(foreground: .rgb(1, 2, 3), background: .rgb(4, 5, 6), isBold: true))
        XCTAssertEqual(style("38:2::10:20:30"), TerminalStyle(foreground: .rgb(10, 20, 30)))
        XCTAssertEqual(style("48:2:10:20:30"), TerminalStyle(background: .rgb(10, 20, 30)))
        XCTAssertEqual(style("38:5:9;3"), TerminalStyle(foreground: .palette(9), isItalic: true))
        XCTAssertEqual(style("58;2;1;2;3;1"), TerminalStyle(isBold: true))       // the underline's colour is not kept
        XCTAssertEqual(style("38;5"), .plain)
    }

    func testHex_ofThePalette() {
        XCTAssertEqual(TerminalColor.rgb(0x12, 0x34, 0x56).hex, 0x123456)
        XCTAssertEqual(TerminalColor.palette(16).hex, 0x000000)
        XCTAssertEqual(TerminalColor.palette(208).hex, 0xFF8700)
        XCTAssertEqual(TerminalColor.palette(231).hex, 0xFFFFFF)
        XCTAssertEqual(TerminalColor.palette(232).hex, 0x080808)
        XCTAssertEqual(TerminalColor.palette(255).hex, 0xEEEEEE)
        XCTAssertNotEqual(TerminalColor.palette(1).hex, TerminalColor.palette(9).hex)
    }

    func testRuns_ofTheSameStyleAreMerged() {
        XCTAssertEqual(runs("\u{1B}[31mone\u{1B}[31m two\u{1B}[2J three"), [TerminalRun("one two three", TerminalStyle(foreground: .palette(1)))])
    }

    func testCursorForward_isPlainSpaces() {
        XCTAssertEqual(TerminalScreen(vt: "a\u{1B}[Cb\u{1B}[3Cc\u{1B}[0Cd").text, "a b   c d")
        XCTAssertEqual(runs("\u{1B}[48;2;1;1;1ma\u{1B}[2Cb"),
                       [TerminalRun("a", TerminalStyle(background: .rgb(1, 1, 1))), TerminalRun("  "), TerminalRun("b", TerminalStyle(background: .rgb(1, 1, 1)))])
    }

    func testOtherSequences_leaveNothing() {
        let vt = "a\u{1B}[2J\u{1B}[?25l\u{1B}[>4;2m\u{1B}[1;5H\u{1B}[2 qb\u{1B}]0;title\u{07}c\u{1B}]8;id=1;file:///tmp/x\u{1B}\\d\u{1B}]8;;\u{1B}\\"
            + "\u{1B}(B\u{1B}=\u{1B}7\u{1B}Pq#0\u{1B}\\e\rf\u{08}\u{07}"
        XCTAssertEqual(runs(vt), [TerminalRun("abcdef")])
    }

    func testCutOffSequences_leaveNothing() {
        for cut in ["a\u{1B}", "a\u{1B}[", "a\u{1B}[38;2;1", "a\u{1B}]8;;http://x", "a\u{1B}("] { XCTAssertEqual(TerminalScreen(vt: cut).text, "a", cut.debugDescription) }
        XCTAssertEqual(TerminalScreen(vt: "a\u{1B}]0;unfinished\r\nb\u{1B}[3\u{1B}[1mc").text, "a\nbc")
    }

    func testATail_startsAtItsFirstWholeLine() {
        XCTAssertEqual(fromFirstWholeLine("8;2;1;2;3mhalf\r\n\u{1B}[1mwhole"), "\u{1B}[1mwhole")
        XCTAssertEqual(fromFirstWholeLine("8;2;1;2;3mhalf\u{1B}[1mrest"), "\u{1B}[1mrest")
        XCTAssertEqual(fromFirstWholeLine("no end"), "no end")
    }

    func testText_isWhatTheTextFormatGives() {
        let vt = " \r\n\u{1B}[0m\u{1B}[1mTitle\u{1B}[0m   \r\n\u{1B}[2Cindented\u{1B}[1Cwords\r\n\r\n$ \u{1B}[32m \u{1B}[0m\r\n\r\n  \r\n"
        XCTAssertEqual(TerminalScreen(vt: vt).text, "\nTitle\n  indented words\n\n$")
    }

    func testSpacesThatShow_stayAtTheEndOfALine() {
        XCTAssertEqual(TerminalScreen(vt: "\u{1B}[41mbar   \u{1B}[0m  ").text, "bar   ")
    }

    func testARealScreen() {
        let vt = " \r\n\u{1B}[0m\u{1B}[38;2;168;168;168m✻\u{1B}[1CChurned for 2s · done 12:21 PM\u{1B}[0m\r\n\r\n"
            + "\u{1B}[0m\u{1B}[38;2;255;255;255m⏺\u{1B}[1C\u{1B}[0m\u{1B}[1mWhat I checked\u{1B}[0m\r\n"
            + "\u{1B}[0m\u{1B}[38;2;168;168;168m\u{1B}[48;2;50;50;50m❯ \u{1B}[0m\u{1B}[38;2;255;255;255m\u{1B}[48;2;50;50;50mtry again\u{1B}[0m\u{1B}[48;2;50;50;50m   \u{1B}[0m\r\n"
            + "\u{1B}[0m\u{1B}[38;2;168;168;168m  ⎿  \u{1B}[0m\u{1B}]8;id=1ez1q9p;file:///private/tmp/a.png\u{1B}\\[Image #1]\u{1B}]8;;\u{1B}\\"
        let screen = TerminalScreen(vt: vt)
        XCTAssertEqual(screen.text, "\n✻ Churned for 2s · done 12:21 PM\n\n⏺ What I checked\n❯ try again   \n  ⎿  [Image #1]")
        XCTAssertEqual(screen.lines[3].runs, [TerminalRun("⏺", TerminalStyle(foreground: .rgb(255, 255, 255))), TerminalRun(" "), TerminalRun("What I checked", TerminalStyle(isBold: true))])
        XCTAssertEqual(screen.lines[4].runs.last, TerminalRun("   ", TerminalStyle(background: .rgb(50, 50, 50))))
    }

    func testUTF8_staysWhole() {
        let text = "┌──┐ │ 👩‍👩‍👧 é e\u{301} 漢字 │ └──┘"
        XCTAssertEqual(TerminalScreen(vt: "\u{1B}[1m" + text).text, text)
    }

    func testPlain_emptyAndLast() {
        XCTAssertTrue(TerminalScreen.empty.isEmpty)
        XCTAssertEqual(TerminalScreen(vt: ""), .empty)
        XCTAssertEqual(TerminalScreen(plain: ""), .empty)
        XCTAssertEqual(TerminalScreen(plain: "a\n\nb").lines, [TerminalLine([TerminalRun("a")]), TerminalLine(), TerminalLine([TerminalRun("b")])])
        XCTAssertEqual(TerminalScreen(plain: "a\nb\nc").last(2).text, "b\nc")
        XCTAssertEqual(TerminalScreen(plain: "a").last(5).text, "a")
    }
}
