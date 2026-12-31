#if os(Linux)
@testable import CoreWebSocket
import Foundation
import XCTest

/// Linux's TLS against real servers, so only when asked for: `REX_TLS_ECHO=wss://host/path` names a public echo server, which is sent the word
/// `hello` and nothing else. The certificates that must not pass are badssl.com's.
final class LinuxTlsTests: XCTestCase {
    private var echo: String {
        get throws {
            guard let address = ProcessInfo.processInfo.environment["REX_TLS_ECHO"] else { throw XCTSkip("set REX_TLS_ECHO to run this") }
            return address
        }
    }

    func testAWordGoesThereAndBackOverTls() async throws {
        // On its own line: thrown inside XCTUnwrap's argument, Linux's XCTest counts the skip as a failure.
        let echo = try echo
        let url = try XCTUnwrap(URL(string: echo))
        let address = WebSocketAddress(.network(host: try XCTUnwrap(url.host), port: url.port ?? 443, isSecure: true), path: url.path.isEmpty ? "/" : url.path)
        let socket = try await PlatformWebSockets().open(address, subprotocol: "", isCompressed: false)
        try socket.send(.text("hello"))
        var messages = socket.messages.makeAsyncIterator()
        // Some echo servers greet first.
        var message = try await messages.next()
        if message != .text("hello") { message = try await messages.next() }
        XCTAssertEqual(message, .text("hello"))
        socket.close()
    }

    func testCertificatesThatDoNotPass_areRefused() async throws {
        _ = try echo
        for host in ["expired.badssl.com", "self-signed.badssl.com", "wrong.host.badssl.com", "untrusted-root.badssl.com"] {
            do {
                _ = try await PlatformWebSockets().open(WebSocketAddress(.network(host: host, port: 443, isSecure: true), path: "/"), subprotocol: "", isCompressed: false)
                XCTFail("\(host) was let in")
            } catch WebSocketError.certificate(let reason) {
                print("\(host): \(reason)")
            }
        }
    }
}
#endif
