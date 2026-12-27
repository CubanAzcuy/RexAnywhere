import CoreUI
import XCTest

final class TerminalInkTests: XCTestCase {
    func testDefaultTextIsUnchanged() {
        let ink = terminalInk(foreground: nil, background: nil, isDim: false, isInverse: false)
        XCTAssertEqual(ink, TerminalInk(foreground: terminalScreenForeground, background: nil, opacity: 1))
    }

    func testDarkColoursAreLightenedUntilReadable() {
        for dark: UInt32 in [0x000000, 0x2E323C, 0x0000EE, 0x800000] {
            let ink = terminalInk(foreground: dark, background: nil, isDim: false, isInverse: false)
            XCTAssertGreaterThanOrEqual(contrastRatio(ink.foreground, terminalScreenBackground), 4.5)
        }
    }

    func testReadableColoursAreKept() {
        XCTAssertEqual(terminalInk(foreground: 0x8FD97C, background: nil, isDim: false, isInverse: false).foreground, 0x8FD97C)
    }

    func testInverseSwapsAndStaysReadable() {
        let ink = terminalInk(foreground: nil, background: nil, isDim: false, isInverse: true)
        XCTAssertEqual(ink.background, terminalScreenForeground)
        XCTAssertEqual(ink.foreground, terminalScreenBackground)
    }

    func testTextOnALightGroundIsDarkened() {
        let ink = terminalInk(foreground: 0xFFFFFF, background: 0xF5F7FA, isDim: false, isInverse: false)
        XCTAssertGreaterThanOrEqual(contrastRatio(ink.foreground, 0xF5F7FA), 4.5)
    }

    func testDimIsSixtyPercent() {
        XCTAssertEqual(terminalInk(foreground: nil, background: nil, isDim: true, isInverse: false).opacity, 0.6)
    }

    func testSignsAreAskedForAsText() {
        XCTAssertEqual(Array(textPresentation("✳ a").unicodeScalars.map(\.value)), [0x2733, 0xFE0E, 0x20, 0x61])
        XCTAssertEqual(textPresentation("plain ~/dir ─│"), "plain ~/dir ─│")
        XCTAssertEqual(textPresentation("✳\u{FE0E}").unicodeScalars.count, 2)
        XCTAssertEqual(textPresentation("✅"), "✅")
    }

    func testRulesAreTold() {
        XCTAssertTrue(isRule("────────────────"))
        XCTAssertTrue(isRule("  ╭──────────╮"))
        XCTAssertFalse(isRule("── Title ──────────"))
        XCTAssertFalse(isRule("--"))
    }
}
