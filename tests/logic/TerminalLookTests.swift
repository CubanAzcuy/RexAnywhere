import CoreUI
import DataRexApi
import Foundation
import XCTest

final class TerminalLookTests: XCTestCase {
    private func terminal(_ program: String = "", title: String = "", label: String = "", directory: String = "", status: ProgramStatus? = nil,
                          tab: String = "") -> RexTerminal {
        RexTerminal(id: "b", sessionId: "s", windowId: "w", label: label, title: title, program: program, directory: directory, status: status, tabLabel: tab)
    }

    func testLinkText_neverShowsAPassword() {
        XCTAssertEqual(linkText(.connecting("http://rex:s3cret@192.168.0.117:7778")), "Connecting to http://rex@192.168.0.117:7778…")
        XCTAssertEqual(linkText(.connecting("https://a%40b:p%3Aw@host.example/rex")), "Connecting to https://a%40b@host.example/rex…")
        XCTAssertEqual(linkText(.connecting("http://127.0.0.1:7777")), "Connecting to http://127.0.0.1:7777…")
        XCTAssertEqual(linkText(.connecting("unix:///tmp/rex.sock")), "Connecting to unix:///tmp/rex.sock…")
        XCTAssertEqual(RexLink.failed("http://u:p@h:1/x?q=a:b@c", reason: "").shownAddress, "http://u@h:1/x?q=a:b@c")
    }

    func testLook_ofKnownPrograms() {
        let known: [(String, String, String, UInt32)] = [
            ("claude", "Claude Code", "✳", 0xFFD97757), ("claude-code", "Claude Code", "✳", 0xFFD97757), ("codex", "Codex", "◎", 0xFF1A1A1A), ("gemini", "Gemini", "✦", 0xFF4285F4),
            ("opencode", "OpenCode", "▣", 0xFF3B3B45), ("pi", "Pi", "π", 0xFF7C5CFF), ("nvim", "Neovim", "N", 0xFF2F7FD1), ("vim", "Vim", "V", 0xFF2F7FD1), ("vi", "Vim", "V", 0xFF2F7FD1),
            ("git", "Git", "±", 0xFF2F9E44), ("lazygit", "Git", "±", 0xFF2F9E44), ("htop", "htop", "≋", 0xFF8B1A1A), ("btop", "btop", "≋", 0xFF8B1A1A), ("top", "top", "≋", 0xFF8B1A1A),
            ("ssh", "SSH", "⇄", 0xFF5C6370), ("/usr/local/bin/Claude", "Claude Code", "✳", 0xFFD97757)]
        for (program, name, glyph, background) in known {
            XCTAssertEqual(programLook(terminal(program)), ProgramLook(name: name, glyph: glyph, background: background), program)
        }
    }

    func testLook_ofShellsAndTheUnknown() {
        for (program, name) in [("-zsh", "zsh"), ("/bin/bash", "bash"), ("fish", "fish"), ("cargo", "cargo"), ("", "Terminal")] {
            XCTAssertEqual(programLook(terminal(program)), ProgramLook(name: name, glyph: ">_", background: 0xFF2B2D33, foreground: 0xFF7EE787), program)
        }
    }

    func testLook_whatTheProgramSaysComesFirst() {
        XCTAssertEqual(programLook(terminal("node", status: ProgramStatus(state: .idle, app: "claude-code"))).name, "Claude Code")
        XCTAssertEqual(programLook(terminal("codex", status: ProgramStatus(state: .idle))).name, "Codex")
    }

    func testTitle() {
        XCTAssertEqual(terminalTitle(terminal("claude", title: "✳ Fix the login")), "Fix the login")
        XCTAssertEqual(terminalTitle(terminal(title: "⠋ Building")), "Building")
        XCTAssertEqual(terminalTitle(terminal(title: "* Thinking")), "Thinking")
        XCTAssertEqual(terminalTitle(terminal(title: "~ /code")), "~ /code")
        XCTAssertEqual(terminalTitle(terminal(title: "a plan")), "a plan")
        XCTAssertEqual(terminalTitle(terminal("zsh", label: "shell")), "zsh")
        XCTAssertEqual(terminalTitle(terminal("claude")), "Claude Code")
    }

    func testTitle_aNamedTabComesFirst_andTheTitleGoesBelow() {
        let named = terminal("claude", title: "✳ Pre-push secrets", label: "shell", tab: "Commit Bot")
        XCTAssertEqual(terminalTitle(named), "Commit Bot")
        XCTAssertEqual(terminalTask(named), "Pre-push secrets")
    }

    func testTitle_rexOwnTabLabelIsNoName() {
        let unnamed = terminal("zsh", title: "Building", label: "shell", tab: "Window 2aaed6d0")
        XCTAssertEqual(terminalTitle(unnamed), "Building")
        XCTAssertEqual(terminalTask(unnamed), "")
        XCTAssertEqual(terminalTitle(terminal("zsh", tab: "Window dressing")), "Window dressing")
    }

    func testTitle_aBlockLabelIsAName_unlessItRepeatsTheProgram() {
        XCTAssertEqual(terminalTitle(terminal("claude", title: "✳ Handover", label: "Web")), "Web")
        XCTAssertEqual(terminalTask(terminal("claude", title: "✳ Handover", label: "Web")), "Handover")
        XCTAssertEqual(terminalTitle(terminal("-zsh", title: "a plan", label: "zsh")), "a plan")
        XCTAssertEqual(terminalTitle(terminal("claude", title: "a plan", label: "Claude Code")), "a plan")
    }

    func testTask_withoutATitle() {
        XCTAssertEqual(terminalTask(terminal("zsh", tab: "Build Bot")), "")
        XCTAssertEqual(terminalTask(terminal("zsh", label: "tests", tab: "Build Bot")), "tests")
        XCTAssertEqual(terminalTask(terminal("zsh", title: "Web", tab: "Web")), "")
    }

    func testDecoding_withoutATabLabel() throws {
        let old = #"{"id":"b","sessionId":"s","windowId":"w","label":"","title":"t","program":"zsh","directory":"~"}"#
        XCTAssertEqual(try JSONDecoder().decode(RexTerminal.self, from: Data(old.utf8)), terminal("zsh", title: "t", directory: "~"))
    }

    func testPlace() {
        XCTAssertEqual(terminalPlace(terminal(directory: "/Users/x/code/app")), "~/code/app")
        XCTAssertEqual(terminalPlace(terminal(directory: "/home/x")), "~")
        XCTAssertEqual(terminalPlace(terminal(directory: "~/code")), "~/code")
        XCTAssertEqual(terminalPlace(terminal(directory: "/var/log")), "/var/log")
        XCTAssertEqual(terminalPlace(terminal(directory: "/Users")), "/Users")
        XCTAssertEqual(terminalPlace(terminal()), "")
    }

    func testDetailAndWord() {
        let cases: [(ProgramStatus?, String, String)] = [
            (nil, "", ""), (ProgramStatus(state: .idle), "", ""),
            (ProgramStatus(state: .blocked, waiting: .permission), "Asks for permission", "Blocked"), (ProgramStatus(state: .blocked, waiting: .question), "Asks a question", "Blocked"),
            (ProgramStatus(state: .blocked, waiting: .auth), "Asks you to sign in", "Blocked"), (ProgramStatus(state: .blocked), "Waits for you", "Blocked"),
            (ProgramStatus(state: .working), "Working", "Working"), (ProgramStatus(state: .working, progress: 40), "Working 40%", "Working"),
            (ProgramStatus(state: .done), "Done", "Done"), (ProgramStatus(state: .error), "Stopped with an error", "Error"),
            (ProgramStatus(state: .working, message: "Reading\nfiles"), "Reading files", "Working")]
        for (status, detail, word) in cases {
            XCTAssertEqual(terminalDetail(terminal("zsh", directory: "~", status: status)), detail)
            XCTAssertEqual(statusWord(terminal(status: status)), word)
        }
    }

    func testLinkText() {
        XCTAssertEqual(linkText(.connected("x")), "")
        XCTAssertEqual(linkText(.failed("x", reason: "no")), "no")
    }
}
