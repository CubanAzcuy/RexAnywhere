@testable import CoreWebSocket
import XCTest

final class WebSocketTests: XCTestCase {
    func testSha1AndBase64_giveTheProofOfTheStandard() {
        // RFC 6455, section 1.3.
        XCTAssertEqual(Base64.encode(Sha1.hash(Array("dGhlIHNhbXBsZSBub25jZQ==258EAFA5-E914-47DA-95CA-C5AB0DC85B11".utf8))), "s3pPLMBiTxaQ9kYGzzhZRbK+xOo=")
        XCTAssertEqual(Base64.encode(Array("a".utf8)), "YQ==")
        XCTAssertEqual(Base64.encode(Array("ab".utf8)), "YWI=")
    }

    func testAFrame_isReadBackAsItWasWritten() throws {
        for size in [0, 5, 125, 126, 65535, 65536, 70000] {
            let frame = Frame(opcode: .binary, payload: (0..<size).map { UInt8(truncatingIfNeeded: $0) })
            let bytes = frame.encoded(maskedWith: [1, 2, 3, 4])
            XCTAssertNil(try Frame.decode(Array(bytes.dropLast()), from: 0), "size \(size)")
            let decoded = try XCTUnwrap(try Frame.decode([9] + bytes + [7], from: 1))
            XCTAssertEqual(decoded.frame, frame)
            XCTAssertEqual(decoded.length, bytes.count)
        }
    }

    func testFragmentsInPieces_becomeOneMessage_andAPingIsAnswered() throws {
        var assembler = MessageAssembler()
        let bytes = [UInt8]([0x01, 0x03]) + Array("Hel".utf8) + [0x89, 0x01, 0x2A] + [0x80, 0x02] + Array("lo".utf8)
        var outputs: [MessageAssembler.Output] = []
        for byte in bytes { outputs += try assembler.add([byte]) }
        XCTAssertEqual(outputs, [.reply(Frame(opcode: .pong, payload: [0x2A])), .message(.text("Hello"))])
    }

    func testAClose_givesItsCodeAndReason() throws {
        var assembler = MessageAssembler()
        let outputs = try assembler.add([0x88, 0x06, 0x03, 0xF0] + Array("full".utf8))
        XCTAssertEqual(outputs.last, .closed(WebSocketClosed(code: 1008, reason: "full")))
    }

    func testTheHandshake_sendsTheSignInItIsGiven() {
        let address = WebSocketAddress(.network(host: "rex.example", port: 443, isSecure: true), path: "/rex/api/control",
                                       authorization: WebSocketAddress.basicAuthorization(user: "user", password: "secret"))
        let request = String(decoding: Handshake(address, subprotocol: "rex.control.v1", keyBytes: Array("the sample nonce".utf8)).request, as: UTF8.self)
        XCTAssertTrue(request.hasPrefix("GET /rex/api/control HTTP/1.1\r\n"))
        XCTAssertTrue(request.contains("\r\nAuthorization: Basic dXNlcjpzZWNyZXQ=\r\n"))
    }

    func testTheHandshake_takesTheRightAnswerOnly() throws {
        let address = WebSocketAddress(.network(host: "rex.example", port: 7777, isSecure: false), path: "/api/control")
        let handshake = Handshake(address, subprotocol: "rex.control.v1", keyBytes: Array("the sample nonce".utf8))
        let request = String(decoding: handshake.request, as: UTF8.self)
        XCTAssertTrue(request.hasPrefix("GET /api/control HTTP/1.1\r\nHost: rex.example:7777\r\n"))
        XCTAssertTrue(request.contains("Sec-WebSocket-Key: dGhlIHNhbXBsZSBub25jZQ==\r\n"))
        let good = "HTTP/1.1 101 Switching Protocols\r\nUpgrade: websocket\r\nsec-websocket-accept: s3pPLMBiTxaQ9kYGzzhZRbK+xOo=\r\nSec-WebSocket-Protocol: rex.control.v1\r\n\r\n"
        XCTAssertNil(try handshake.answer(in: Array(good.utf8.dropLast(2))))
        XCTAssertEqual(try handshake.answer(in: Array(good.utf8) + [1, 2]), Handshake.Answer(rest: [1, 2], isCompressed: false))
        XCTAssertThrowsError(try handshake.answer(in: Array("HTTP/1.1 403 Forbidden\r\n\r\n{\"error\":\"no\"}".utf8))) {
            XCTAssertEqual($0 as? WebSocketError, .refused(status: 403, body: "{\"error\":\"no\"}"))
        }
        XCTAssertThrowsError(try handshake.answer(in: Array(good.replacingOccurrences(of: "s3pP", with: "XXXX").utf8)))
    }
}
