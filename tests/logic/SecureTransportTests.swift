@testable import CoreWebSocket
import CoreRex
import DataRexApi
import DataRexImpl
import Foundation
import XCTest

/// A secure connection in memory: it answers the handshake, then gives the frames a test puts in.
private final class FakeTransport: ByteTransport, @unchecked Sendable {
    private let condition = NSCondition()
    private var incoming: [[UInt8]] = []
    private var isHungUp = false
    private var log: [String] = []
    private(set) var sent: [[UInt8]] = []

    var calls: [String] { condition.lock(); defer { condition.unlock() }; return log }

    func give(_ bytes: [UInt8]) {
        condition.lock(); defer { condition.unlock() }
        incoming.append(bytes)
        condition.signal()
    }

    func send(_ bytes: [UInt8]) throws {
        condition.lock(); defer { condition.unlock() }
        sent.append(bytes)
        log.append("send")
        guard sent.count == 1 else { return }
        let request = String(decoding: bytes, as: UTF8.self)
        let key = request.components(separatedBy: "Sec-WebSocket-Key: ").last!.components(separatedBy: "\r\n").first!
        let proof = Base64.encode(Sha1.hash(Array((key + "258EAFA5-E914-47DA-95CA-C5AB0DC85B11").utf8)))
        incoming.append(Array("HTTP/1.1 101 Switching Protocols\r\nSec-WebSocket-Accept: \(proof)\r\nSec-WebSocket-Protocol: echo\r\n\r\n".utf8))
        condition.signal()
    }

    func receive(timeoutMs: Int32) throws -> [UInt8]? {
        condition.lock(); defer { condition.unlock() }
        while incoming.isEmpty && !isHungUp { condition.wait() }
        return incoming.isEmpty ? [] : incoming.removeFirst()
    }

    func hangUp() {
        condition.lock(); defer { condition.unlock() }
        isHungUp = true
        log.append("hangUp")
        condition.signal()
    }

    func release() {
        condition.lock(); defer { condition.unlock() }
        log.append("release")
    }
}

/// A server whose certificate does not pass, counting how often it is asked.
private final class RefusedCertificate: WebSocketDialer, @unchecked Sendable {
    private let lock = NSLock()
    private var count = 0
    var opened: Int { lock.withLock { count } }

    func open(_ address: WebSocketAddress, subprotocol: String, isCompressed: Bool) async throws -> any WebSocket {
        lock.withLock { count += 1 }
        throw WebSocketError.certificate("it has run out")
    }
}

final class SecureTransportTests: XCTestCase {
    private let secureAddress = WebSocketAddress(.network(host: "rex.example", port: 443, isSecure: true), path: "/api/control")

    func testASecureAddress_goesOverTheTransportThatWasGiven() async throws {
        let transport = FakeTransport()
        let dialer = PosixWebSockets(secure: { host, port, _ in
            XCTAssertEqual(host, "rex.example")
            XCTAssertEqual(port, 443)
            return transport
        })

        let socket = try await dialer.open(secureAddress, subprotocol: "echo")
        try socket.send(.text("hello"))
        transport.give([0x81, 0x02] + Array("hi".utf8))

        var messages = socket.messages.makeAsyncIterator()
        let message = try await messages.next()
        XCTAssertEqual(message, .text("hi"))
        XCTAssertTrue(String(decoding: transport.sent[0], as: UTF8.self).hasPrefix("GET /api/control HTTP/1.1\r\nHost: rex.example\r\n"))
        XCTAssertEqual(transport.sent.count, 2)
        socket.close()
        while (try? await messages.next()) != nil {}
        for _ in 0..<100 where transport.calls.last != "release" { try await Task.sleep(nanoseconds: 10_000_000) }
        XCTAssertEqual(transport.calls, ["send", "send", "send", "hangUp", "release"])
    }

    func testWithoutASecureTransport_anHttpsAddressSaysSo() async {
        do {
            _ = try await PosixWebSockets().open(secureAddress, subprotocol: "echo")
            XCTFail("it opened")
        } catch {
            XCTAssertEqual(error as? WebSocketError, .unsupported("https addresses can't be opened on this platform yet"))
        }
    }

    func testACertificateThatDoesNotPass_isToldInWords() async {
        let dialer = PosixWebSockets(secure: { _, _, _ in throw WebSocketError.certificate("it has run out") })
        do {
            _ = try await dialer.open(secureAddress, subprotocol: "echo")
            XCTFail("it opened")
        } catch {
            XCTAssertEqual(describe(error), "The server's certificate is not trusted: it has run out.")
        }
    }

    @MainActor
    func testACertificateThatDoesNotPass_isNotTriedAgain() async throws {
        let dialer = RefusedCertificate()
        let rex = LiveRexRepository(webSockets: dialer, rexClient: RexClient(name: "RexAnywhere tests", version: "0.1", platform: "other"))
        rex.connect(to: "https://rex.example")
        try await Task.sleep(nanoseconds: 2_600_000_000)        // past the two seconds before another try
        XCTAssertEqual(dialer.opened, 1)
        XCTAssertEqual(rex.link, .failed("https://rex.example", reason: "The server's certificate is not trusted: it has run out."))
        rex.disconnect()
    }
}
