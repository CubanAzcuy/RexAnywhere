@testable import CoreRex
@testable import CoreWebSocket
import DataRexApi
@testable import DataRexImpl
import XCTest

/// A server with one session and one terminal, which answers each request at once.
private final class OneTerminalSocket: WebSocket, @unchecked Sendable {
    let messages: AsyncThrowingStream<WebSocketMessage, Error>
    private let out: AsyncThrowingStream<WebSocketMessage, Error>.Continuation

    init() { (messages, out) = AsyncThrowingStream<WebSocketMessage, Error>.makeStream() }

    func send(_ message: WebSocketMessage) throws {
        guard case .text(let text) = message, let request = JSONValue(parsing: text) else { return }
        guard request["type"].string == "request", let id = request["id"].string else {
            return answer(["type": "welcome", "protocol": "rex.control.v1"])
        }
        let method = request["method"].string ?? ""
        let result: JSONValue = switch method {
        case "session.attach_all": ["sessions": [["session_id": "s", "label": "work"]]]
        case "session.view": ["session_id": "s", "revision": 1, "windows": [["window_id": "w", "layers": [["blocks": [
            ["block_id": "b", "creator_name": "com.superlogical.terminal"]]]]]]]
        case "com.superlogical.terminal.title": ["title": "vim"]
        default: [:]
        }
        answer(["type": "response", "id": .string(id), "payload": result])
    }

    private func answer(_ value: [String: JSONValue]) { out.yield(.text(JSONValue.object(value).text)) }

    func close() { out.finish() }
}

private struct OneTerminalDialer: WebSocketDialer {
    func open(_ address: WebSocketAddress, subprotocol: String, isCompressed: Bool) async throws -> any WebSocket { OneTerminalSocket() }
}

/// What was shown at each change. Main thread only.
private final class Shown {
    var snapshots: [RexSnapshot] = []
}

final class FirstReadTests: XCTestCase {
    /// Rows that appear bare and grow afterwards move under a finger that taps one.
    @MainActor
    func testTheFirstRead_isShownOnlyWhenItIsWhole() async throws {
        let rex = LiveRexRepository(webSockets: OneTerminalDialer(), rexClient: RexClient(name: "RexAnywhere tests", version: "0.1", platform: "other"))
        let shown = Shown()
        rex.onChange = { [unowned rex] in if !rex.snapshot.sessions.isEmpty { shown.snapshots.append(rex.snapshot) } }
        rex.connect(to: "http://rex.example:7777")
        for _ in 0..<500 where rex.link != .connected("http://rex.example:7777") { try await Task.sleep(nanoseconds: 10_000_000) }

        XCTAssertEqual(rex.link, .connected("http://rex.example:7777"))
        XCTAssertFalse(shown.snapshots.isEmpty)
        XCTAssertEqual(Set(shown.snapshots.map { $0.terminals.map(\.title) }), [["vim"]])
        rex.disconnect()
    }
}
