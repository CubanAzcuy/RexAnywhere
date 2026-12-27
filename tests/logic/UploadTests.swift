import CorePresenter
@testable import CoreRex
@testable import CoreWebSocket
import DataRexApi
@testable import DataRexImpl
import FeaturePaneApi
@testable import FeaturePaneImpl
import Foundation
import XCTest

/// A data connection that answers as Rex's server was seen to: WELCOME and its early half-close, then a close when our half is closed.
private final class FakeDataSocket: WebSocket, @unchecked Sendable {
    let messages: AsyncThrowingStream<WebSocketMessage, Error>
    private let out: AsyncThrowingStream<WebSocketMessage, Error>.Continuation
    var sent: [[UInt8]] = []
    var answer: [UInt8] = [0x81] + Array(repeating: 0, count: 31)
    var closeCode = 1000

    init() { (messages, out) = AsyncThrowingStream<WebSocketMessage, Error>.makeStream() }

    func send(_ message: WebSocketMessage) throws {
        guard case .binary(let bytes) = message else { return XCTFail("only binary messages") }
        sent.append(bytes)
        if sent.count == 1 {
            out.yield(.binary(answer))
            out.yield(.binary([]))
        } else if bytes.isEmpty {
            out.finish(throwing: WebSocketClosed(code: closeCode, reason: ""))
        }
    }

    func close() { out.finish(throwing: WebSocketClosed(code: 1006, reason: "closed here")) }
}

private struct FakeDialer: WebSocketDialer {
    let socket: FakeDataSocket
    func open(_ address: WebSocketAddress, subprotocol: String, isCompressed: Bool) async throws -> any WebSocket {
        XCTAssertFalse(isCompressed)
        XCTAssertEqual(address.path, "/api/data")
        XCTAssertEqual(subprotocol, "rex.data.bytes.v1")
        return socket
    }
}

@MainActor
final class UploadTests: XCTestCase {
    private let rex = FakeRex(), toaster = Toaster()
    private let endpoint = RexEndpoint("localhost:7777")!
    private let ticket = "AAECAwQFBgcICQoLDA0ODw"
    private let photo = OutgoingFile(name: "photo.jpg", bytes: Array(repeating: 7, count: 1000))

    private func pane(_ messages: @escaping (String) -> Void) -> PresenterTester<PanePresenter> {
        rex.snapshot = work
        rex.link = .connected("x")
        _ = toaster.attach(messages)
        return PresenterTester { [rex, toaster] in PanePresenter(key: Pane(terminalId: "b2"), rex: rex, toaster: toaster, copier: Copier(), sender: TerminalSender(rex: rex, toaster: toaster)) }
    }

    func testPickedFiles_reachTheServer_withProgressShown_whileTypingGoesOn() async throws {
        var messages: [String] = []
        let screen = pane { messages.append($0) }
        rex.holdsUploads = true
        screen.send(.filesPicked([photo]))
        let sending = try await screen.state { $0.upload?.sent == 500 }
        XCTAssertEqual(sending.upload?.label, "Sending photo.jpg…  50%")
        screen.send(.typed("ls"))
        screen.send(.filesPicked([photo]))              // not while the first is on its way
        try await screen.settle()
        XCTAssertEqual(rex.typed, ["ls"])
        XCTAssertEqual(rex.uploads, [[photo]])
        XCTAssertEqual(messages, ["Wait until the files before are sent."])
        rex.holdsUploads = false
        try await screen.state { $0.upload == nil }
        XCTAssertEqual(messages.count, 1)
    }

    func testAnUploadThatFails_saysWhy_andTheLineGoes() async throws {
        var messages: [String] = []
        let screen = pane { messages.append($0) }
        rex.failure = RexFailure(code: "conflict", message: "Too many uploads.", status: 409)
        screen.send(.filesPicked([photo]))
        try await screen.state { $0.upload != nil }
        try await screen.state { $0.upload == nil }
        screen.send(.pickFailed("big.bin is over 50 MB"))
        XCTAssertEqual(messages, ["Too many uploads.", "big.bin is over 50 MB"])
    }

    func testTheDataStream_saysHello_sendsInPieces_andClosesItsHalf() async throws {
        let socket = FakeDataSocket()
        let bytes = (0..<150_000).map { UInt8(truncatingIfNeeded: $0) }
        var progress: [Int] = []
        try await RexData.send(bytes, ticket: ticket, to: endpoint, FakeDialer(socket: socket)) { progress.append($0) }
        XCTAssertEqual(socket.sent.first, [1] + Array(0...15))
        XCTAssertEqual(socket.sent.dropFirst().map(\.count), [65536, 65536, 18928, 0])
        XCTAssertEqual(Array(socket.sent.dropFirst().joined()), bytes)
        XCTAssertEqual(progress, [65536, 131_072, 150_000])
    }

    func testTheDataStream_aRefusalOrAnotherClose_fails() async throws {
        let refused = FakeDataSocket()
        refused.answer = [0x82, 0x01]
        do {
            try await RexData.send([1], ticket: ticket, to: endpoint, FakeDialer(socket: refused)) { _ in }
            XCTFail("refused")
        } catch { XCTAssertEqual(describe(error), "The server no longer knows this upload. Try again.") }
        XCTAssertEqual(refused.sent.count, 1)
        let failed = FakeDataSocket()
        failed.closeCode = 1011
        do {
            try await RexData.send([1], ticket: ticket, to: endpoint, FakeDialer(socket: failed)) { _ in }
            XCTFail("failed")
        } catch { XCTAssertEqual(describe(error), "The server didn't take the file (status 1011).") }
    }

    func testTooBigAFile_isRefused() {
        XCTAssertNil(Uploads.refusal(name: "a", size: Uploads.largestFile))
        XCTAssertEqual(Uploads.refusal(name: "a", size: Uploads.largestFile + 1), "a is over 50 MB, which is the most this app sends.")
        XCTAssertNotNil(Uploads.refusal(together: Uploads.largestTogether + 1))
    }

    func testAnEmptyBinaryMessage_andAClosesStatus_gettingThrough() throws {
        let frame = Frame(opcode: .binary, payload: [])
        XCTAssertEqual(frame.encoded(maskedWith: [1, 2, 3, 4]), [0x82, 0x80, 1, 2, 3, 4])
        var assembler = MessageAssembler()
        let outputs = try assembler.add([0x82, 0x00, 0x88, 0x02, 0x03, 0xE8])
        XCTAssertEqual(outputs.first, .message(.binary([])))
        XCTAssertEqual(outputs.last, .closed(WebSocketClosed(code: 1000, reason: "")))
    }

    /// With `REX_LIVE=1`: in a session of its own on the server at `$REX_SERVER`, which it kills again. Needs the `rex` command.
    func testLive_uploadTypesThePaths_andTheBytesArrive() async throws {
        let environment = ProcessInfo.processInfo.environment
        try XCTSkipUnless(environment["REX_LIVE"] == "1")
        let address = environment["REX_SERVER"] ?? "http://127.0.0.1:7777"
        let rex = LiveRexRepository(webSockets: PlatformWebSockets(), rexClient: RexClient(name: "RexAnywhere tests", version: "0.1", platform: "other"))
        rex.connect(to: address)
        defer { rex.disconnect() }
        try await wait { rex.link == .connected(address) }
        let made = try await rex.newSession(label: "ra-upload-test-live", TerminalProgram(command: "cat > /dev/null"))
        try await wait { rex.snapshot.terminal(made) != nil }
        let terminal = try XCTUnwrap(rex.snapshot.terminal(made))
        let files = [OutgoingFile(name: "ra-live-one.bin", bytes: (0..<200_000).map { UInt8(truncatingIfNeeded: $0 &* 31) }),
                     OutgoingFile(name: "ra-live-two.txt", bytes: Array("hello\n".utf8))]
        var paths: [String] = []
        do {
            var progress: [UploadProgress] = []
            try await rex.upload(files, to: terminal) { progress.append($0) }
            XCTAssertEqual(progress.last?.sent, 200_006)
            var screen = ""
            for _ in 0..<50 where !screen.contains("ra-live-two.txt") {
                try await Task.sleep(for: .milliseconds(100))
                screen = try await rex.screen(of: terminal).text
            }
            paths = typedUploads(screen)
            print("REX_LIVE upload typed:", paths)
            XCTAssertEqual(paths.count, 2)
            for (path, file) in zip(paths, files) {
                XCTAssertEqual((try? Data(contentsOf: URL(fileURLWithPath: path))).map(Array.init), file.bytes, path)
            }
        } catch { XCTFail(describe(error)) }
        for path in paths { try? FileManager.default.removeItem(atPath: path) }
        try await rex.close(session: terminal.sessionId)
    }

    /// The uploads' paths on a screen, which are typed as a shell reads them and wrap over its lines.
    private func typedUploads(_ screen: String) -> [String] {
        let words = screen.replacingOccurrences(of: "\n", with: "").replacingOccurrences(of: "\\ ", with: "\u{1}").split(separator: " ")
        var paths: [String] = []
        for word in words where word.contains("/rex/uploads/") {
            let path = word.replacingOccurrences(of: "\u{1}", with: " ")
            // A shell that wasn't reading yet shows what was typed twice.
            if let start = path.range(of: NSHomeDirectory())?.lowerBound, !paths.contains(String(path[start...])) { paths.append(String(path[start...])) }
        }
        return paths
    }

    private func wait(_ isIt: () -> Bool) async throws {
        for _ in 0..<500 where !isIt() { try await Task.sleep(for: .milliseconds(10)) }
        XCTAssertTrue(isIt())
    }
}
