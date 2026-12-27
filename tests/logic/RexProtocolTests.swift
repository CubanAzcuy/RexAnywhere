import CoreRex
import CoreWebSocket
import XCTest

final class RexProtocolTests: XCTestCase {
    func testAddresses_asPeopleTypeThem() {
        XCTAssertEqual(RexEndpoint("https://rex.tail1234.ts.net")?.transport, .network(host: "rex.tail1234.ts.net", port: 443, isSecure: true))
        XCTAssertEqual(RexEndpoint("rex.tail1234.ts.net")?.text, "https://rex.tail1234.ts.net")
        XCTAssertEqual(RexEndpoint(" http://100.64.0.7:7777/ ")?.transport, .network(host: "100.64.0.7", port: 7777, isSecure: false))
        XCTAssertEqual(RexEndpoint("mac-mini:7777")?.text, "http://mac-mini:7777")
        XCTAssertEqual(RexEndpoint("https://me@host:8443")?.text, "https://host:8443")
        XCTAssertEqual(RexEndpoint("[fd7a::1]:7777")?.transport, .network(host: "fd7a::1", port: 7777, isSecure: false))
        XCTAssertEqual(RexEndpoint("unix:///Users/me/Library/Application%20Support/rex/server.sock")?.transport, .unixSocket(path: "/Users/me/Library/Application Support/rex/server.sock"))
        for wrong in ["", "ssh://host", "host:port", "--help", "host:0"] { XCTAssertNil(RexEndpoint(wrong), wrong) }
    }

    func testAView_keepsOnlyTerminals_andWhatWasKnownOfThem() {
        let listed = RexSnapshot().listing([["session_id": "s1", "label": "work"]])
        let view: JSONValue = ["session_id": "s1", "label": "work", "revision": 7, "active_window_id": "w1", "windows": [
            ["window_id": "w1", "label": "editor", "layers": [["kind": "tiled", "blocks": [
                ["block_id": "b1", "label": "shell", "creator_name": "com.superlogical.terminal"],
                ["block_id": "b2", "creator_name": "com.superlogical.onboarding"]]]]]]]
        var snapshot = listed.viewing(view).updating(terminal: "b1") { $0.status = ProgramStatus(state: .blocked, waiting: .permission, app: "claude-code") }
        XCTAssertEqual(snapshot.sessions[0].windows[0].terminals.map(\.id), ["b1"])
        XCTAssertEqual(snapshot.needingYou.map(\.id), ["b1"])
        snapshot = snapshot.viewing(view)
        XCTAssertEqual(snapshot.terminal("b1")?.status?.waiting, .permission)
        var older = view
        if case .object(var fields) = older { fields["revision"] = 3; fields["windows"] = []; older = .object(fields) }
        XCTAssertEqual(snapshot.viewing(older), snapshot)
        XCTAssertEqual(snapshot.removing(session: "s1").sessions, [])
    }

    func testProgramStatus_isTheRootRecord() {
        let records: JSONValue = [["id": "build", "state": "working"], ["state": "blocked", "kind": "question", "effective_app": "codex", "msg": "Which one?"]]
        XCTAssertEqual(ProgramStatus(records: records), ProgramStatus(state: .blocked, waiting: .question, app: "codex", message: "Which one?"))
        XCTAssertNil(ProgramStatus(records: []))
    }

    func testKeys_asRexTakesThem() {
        XCTAssertEqual(TerminalKey("c").event?["key"], "key_c")
        XCTAssertEqual(TerminalKey("c").event?["mods"], "ctrl")
        XCTAssertEqual(TerminalKey("c").event?["unshifted_codepoint"], 99)
        XCTAssertEqual(TerminalKey(.tab, shift: true).event?["mods"], "shift")
        XCTAssertEqual(TerminalKey(.up).event?["key"], "arrow_up")
        XCTAssertEqual(TerminalKey(.tab, shift: true).label, "⇧Tab")
        XCTAssertNil(TerminalKey("é").event)
    }

    /// Against the Rex server of this computer, if one runs: REX_LIVE=1 swift test. It only reads.
    func testLive_theServerOfThisComputerAnswers() async throws {
        guard ProcessInfo.processInfo.environment["REX_LIVE"] != nil else { throw XCTSkip("set REX_LIVE to talk to the Rex server of this computer") }
        let address = ProcessInfo.processInfo.environment["REX_SERVER"] ?? "unix://\(NSHomeDirectory())/Library/Application Support/rex/server.sock"
        let endpoint = try XCTUnwrap(RexEndpoint(address))
        let control = try await RexControl.open(PlatformWebSockets(), endpoint, client: RexClient(name: "RexAnywhere tests", version: "0", platform: "macos"))
        XCTAssertEqual(control.welcome.apiRevision, RexControl.apiRevision)
        XCTAssertNotNil(control.welcome.clientId)
        let version = try await control.call("server.version")
        XCTAssertNotNil(version["rex_version"].string)
        var snapshot = RexSnapshot().listing(try await control.call("session.attach_all", ["event_scope": "session"])["sessions"])
        for session in snapshot.sessions { snapshot = snapshot.viewing(try await control.call("session.view", ["session_id": .string(session.id)])) }
        print("live:", snapshot.sessions.map { "\($0.label): \($0.windows.map { "\($0.label)[\($0.terminals.count)]" })" })
        // Every screen as the app reads it: styled text with no escape left in it.
        for terminal in snapshot.terminals.prefix(4) {
            let read = try await control.callBlock("com.superlogical.terminal.format", session: terminal.sessionId, block: terminal.id, ["format": "vt", "trim": true, "max_bytes": 98304])
            let screen = TerminalScreen(vt: read["content"].string ?? "")
            XCTAssertFalse(screen.text.unicodeScalars.contains { $0 == "\u{1B}" || $0 == "\r" })
            print("live screen:", screen.lines.count, "lines,", screen.lines.reduce(0) { $0 + $1.runs.count }, "runs")
        }
        do {
            try await control.call("no.such.method")
            XCTFail("a method that doesn't exist was answered")
        } catch let failure as RexFailure { XCTAssertEqual(failure.status, 404) }
        control.close()
        for await _ in control.events {}
        XCTAssertNotNil(control.closed)
    }
}
