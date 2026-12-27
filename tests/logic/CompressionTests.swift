@testable import CoreRex
@testable import CoreWebSocket
import DataRexApi
@testable import DataRexImpl
import Foundation
import XCTest

/// Opens real sockets and keeps them, so that a test can count what went over them.
private final class CountingDialer: WebSocketDialer, @unchecked Sendable {
    private let asksForCompression: Bool
    private let lock = NSLock()
    private var opened: [PosixWebSocket] = []

    var sockets: [PosixWebSocket] { lock.withLock { opened } }

    init(compression: Bool) { asksForCompression = compression }

    func open(_ address: WebSocketAddress, subprotocol: String, isCompressed: Bool) async throws -> any WebSocket {
        let socket = try await PosixWebSockets().open(address, subprotocol: subprotocol, isCompressed: isCompressed && asksForCompression)
        if let posix = socket as? PosixWebSocket { lock.withLock { opened.append(posix) } }
        return socket
    }
}

@MainActor
final class CompressionTests: XCTestCase {
    /// "Hello", as RFC 7692, section 7.2.3, compresses it.
    private let hello: [UInt8] = [0xF2, 0x48, 0xCD, 0xC9, 0xC9, 0x07, 0x00]
    private let address = WebSocketAddress(.network(host: "rex.example", port: 7777, isSecure: false), path: "/api/control")
    private let offer = "Sec-WebSocket-Extensions: permessage-deflate; client_no_context_takeover; server_no_context_takeover\r\n"

    private func handshake(offering: Bool) -> Handshake {
        Handshake(address, subprotocol: "rex.control.v1", keyBytes: Array("the sample nonce".utf8), offersCompression: offering)
    }

    private func answer(_ extensions: [String]) -> [UInt8] {
        let lines = ["HTTP/1.1 101 Switching Protocols", "Sec-WebSocket-Accept: s3pPLMBiTxaQ9kYGzzhZRbK+xOo=", "Sec-WebSocket-Protocol: rex.control.v1"]
            + extensions.map { "Sec-WebSocket-Extensions: \($0)" } + ["", ""]
        return Array(lines.joined(separator: "\r\n").utf8)
    }

    func testTheOffer_isSentOnlyWhereAskedFor() {
        XCTAssertTrue(String(decoding: handshake(offering: true).request, as: UTF8.self).contains(offer))
        XCTAssertFalse(String(decoding: handshake(offering: false).request, as: UTF8.self).contains("Extensions"))
    }

    func testTheAnswer_saysWhetherMessagesAreCompressed() throws {
        let asked = handshake(offering: true)
        XCTAssertEqual(try asked.answer(in: answer([]))?.isCompressed, false)
        for good in ["permessage-deflate; server_no_context_takeover; client_no_context_takeover",
                     "permessage-deflate;server_no_context_takeover",
                     "PerMessage-Deflate; server_no_context_takeover; server_max_window_bits=10",
                     "permessage-deflate; server_max_window_bits=\"15\"; server_no_context_takeover"] {
            XCTAssertEqual(try asked.answer(in: answer([good]))?.isCompressed, true, good)
        }
        for bad in [["permessage-deflate"],                                                            // would keep its window
                    ["permessage-deflate; server_no_context_takeover; client_max_window_bits=10"],      // not offered
                    ["permessage-deflate; server_no_context_takeover; server_max_window_bits=16"],
                    ["permessage-deflate; server_no_context_takeover; server_max_window_bits"],
                    ["permessage-deflate; server_no_context_takeover; server_no_context_takeover"],
                    ["permessage-deflate; server_no_context_takeover; something"],
                    ["x-webkit-deflate-frame"],
                    ["permessage-deflate; server_no_context_takeover", "permessage-deflate; server_no_context_takeover"]] {
            XCTAssertThrowsError(try asked.answer(in: answer(bad)), bad.joined(separator: " | "))
        }
        XCTAssertThrowsError(try handshake(offering: false).answer(in: answer(["permessage-deflate; server_no_context_takeover"])))
    }

    func testACompressedFrame_isRead_alsoInFragments() throws {
        var assembler = MessageAssembler(isCompressed: true)
        XCTAssertEqual(try assembler.add([0xC1, 0x07] + hello), [.message(.text("Hello"))])
        // Again: nothing is kept from the message before.
        XCTAssertEqual(try assembler.add([0xC1, 0x07] + hello), [.message(.text("Hello"))])
        // The RFC's two fragments, with a ping between them.
        let fragments = [UInt8]([0x41, 0x03]) + hello[..<3] + [0x89, 0x00, 0x80, 0x04] + hello[3...]
        XCTAssertEqual(try assembler.add(fragments), [.reply(Frame(opcode: .pong, payload: [])), .message(.text("Hello"))])
        // A block that ends the stream (BFINAL), and an empty message.
        XCTAssertEqual(try assembler.add([0xC2, 0x08, 0xF3, 0x48, 0xCD, 0xC9, 0xC9, 0x07, 0x00, 0x00]), [.message(.binary(Array("Hello".utf8)))])
        XCTAssertEqual(try assembler.add([0xC1, 0x01, 0x00]), [.message(.text(""))])
        // Small messages may still come as they are.
        XCTAssertEqual(try assembler.add([0x81, 0x02] + Array("ok".utf8)), [.message(.text("ok"))])
    }

    func testRsv1_isRefused_whereItMayNotBe() {
        var plain = MessageAssembler()
        XCTAssertThrowsError(try plain.add([0xC1, 0x07] + hello)) { XCTAssertEqual(($0 as? WebSocketClosed)?.code, 1002) }
        for bytes: [UInt8] in [[0xC9, 0x00], [0xC8, 0x00], [0x01, 0x01, 0x61, 0xC0, 0x00], [0xA1, 0x00]] {
            var compressed = MessageAssembler(isCompressed: true)
            XCTAssertThrowsError(try compressed.add(bytes), "\(bytes)") { XCTAssertEqual(($0 as? WebSocketClosed)?.code, 1002) }
        }
    }

    func testALargeMessage_goesThroughAndBack() throws {
        var random = SystemRandomNumberGenerator()
        let text = (0..<20_000).map { "line \($0): \u{1B}[32mok\u{1B}[0m é" }.joined(separator: "\n")
        let noise = (0..<300_000).map { _ in UInt8.random(in: 0...255, using: &random) }        // more than one piece of output
        for message in [WebSocketMessage.text(text), .binary(noise), .binary([UInt8](repeating: 0, count: 1_000_000))] {
            let frame = try Frame.carrying(message, compressing: true)
            XCTAssertTrue(frame.isCompressed)
            var assembler = MessageAssembler(isCompressed: true)
            let bytes = frame.encoded(maskedWith: [1, 2, 3, 4])
            XCTAssertEqual(bytes[0] & 0x40, 0x40)
            XCTAssertEqual(try assembler.add(bytes), [.message(message)])
        }
        XCTAssertLessThan(try Frame.carrying(.text(text), compressing: true).payload.count, text.utf8.count / 4)
    }

    func testASmallMessage_isSentAsItIs() throws {
        let small = String(repeating: "a", count: 511), large = String(repeating: "a", count: 512)
        XCTAssertEqual(try Frame.carrying(.text(small), compressing: true), Frame(opcode: .text, payload: Array(small.utf8)))
        XCTAssertTrue(try Frame.carrying(.text(large), compressing: true).isCompressed)
        XCTAssertFalse(try Frame.carrying(.text(large), compressing: false).isCompressed)
    }

    func testAMessageThatOpensTooLarge_orIsNoDeflate_isRefused() throws {
        let zeros = try PerMessageDeflate.compress([UInt8](repeating: 0, count: 200_000))
        XCTAssertEqual(try PerMessageDeflate.inflate(zeros, limit: 200_000).count, 200_000)
        XCTAssertThrowsError(try PerMessageDeflate.inflate(zeros, limit: 199_999)) { XCTAssertEqual(($0 as? WebSocketClosed)?.code, 1009) }
        var assembler = MessageAssembler(isCompressed: true, largestInflated: 1000)
        let frame = Frame(opcode: .binary, payload: zeros, isCompressed: true)
        XCTAssertThrowsError(try assembler.add(frame.encoded(maskedWith: [1, 2, 3, 4]))) { XCTAssertEqual(($0 as? WebSocketClosed)?.code, 1009) }
        XCTAssertThrowsError(try PerMessageDeflate.inflate([0xFF, 0xFF, 0xFF], limit: 1000)) { XCTAssertEqual(($0 as? WebSocketClosed)?.code, 1007) }
    }

    /// With `REX_LIVE=1`: in a session of its own on the server at `$REX_SERVER`, which it kills again. The same screen is read with
    /// compression and without, and the bytes on the wire are counted.
    func testLive_aScreenReadsTheSameCompressed_withFewerBytes() async throws {
        let environment = ProcessInfo.processInfo.environment
        try XCTSkipUnless(environment["REX_LIVE"] == "1")
        let address = environment["REX_SERVER"] ?? "http://127.0.0.1:7777"
        let maker = repository(CountingDialer(compression: true))
        maker.connect(to: address)
        defer { maker.disconnect() }
        try await wait { maker.link == .connected(address) }
        let listing = "ls -l /usr/bin /usr/sbin /usr/lib | head -1400; echo RA-''END; cat > /dev/null"
        let made = try await maker.newSession(label: "ra-compress-test-live", TerminalProgram(command: listing))
        try await wait { maker.snapshot.terminal(made) != nil }
        let terminal = try XCTUnwrap(maker.snapshot.terminal(made))
        do {
            var shown = ""
            for _ in 0..<100 where !shown.contains("RA-END") {
                try await Task.sleep(for: .milliseconds(100))
                shown = try await maker.screen(of: terminal).text
            }
            XCTAssertTrue(shown.contains("RA-END"))
            let plain = try await read(terminal, at: address, compression: false)
            let compressed = try await read(terminal, at: address, compression: true)
            XCTAssertEqual(compressed.screen, plain.screen)
            XCTAssertGreaterThan(plain.screen.lines.count, 500)
            XCTAssertLessThan(compressed.received, plain.received / 2)
            print("REX_LIVE screen of \(plain.screen.lines.count) lines, \(plain.screen.text.utf8.count) bytes of text. On the wire:",
                  "uncompressed \(plain.received) received, \(plain.sent) sent;", "compressed \(compressed.received) received, \(compressed.sent) sent")
        } catch { XCTFail(describe(error)) }
        try await maker.close(session: terminal.sessionId)
    }

    private func repository(_ dialer: CountingDialer) -> LiveRexRepository {
        LiveRexRepository(webSockets: dialer, rexClient: RexClient(name: "RexAnywhere tests", version: "0.1", platform: "other"))
    }

    /// One first read of the screen by the app's code on a connection of its own, and the bytes it took.
    private func read(_ terminal: RexTerminal, at address: String, compression: Bool) async throws -> (screen: TerminalScreen, received: Int, sent: Int) {
        let dialer = CountingDialer(compression: compression)
        let rex = repository(dialer)
        rex.connect(to: address)
        defer { rex.disconnect() }
        try await wait { rex.link == .connected(address) && rex.snapshot.terminal(terminal.id) != nil }
        try await Task.sleep(for: .milliseconds(500))           // what follows a connection has come
        let socket = try XCTUnwrap(dialer.sockets.last)
        XCTAssertEqual(socket.isCompressed, compression)
        let before = socket.wireBytes
        let screen = try await rex.screen(of: terminal)
        let after = socket.wireBytes
        return (screen, after.received - before.received, after.sent - before.sent)
    }

    private func wait(_ isIt: () -> Bool) async throws {
        for _ in 0..<500 where !isIt() { try await Task.sleep(for: .milliseconds(10)) }
        XCTAssertTrue(isIt())
    }
}
