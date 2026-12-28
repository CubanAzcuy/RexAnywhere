import Foundation
import SwiftMultiplatformPlatformBridge
import SwiftMultiplatformRuntime

/// Java's `SSLSocket`, which is in `Tls.kt`, reached through the platform bridge. The bridge answers on the main thread, so `open` and
/// `receive`, which wait, are only called on the WebSocket's own threads; the rest only leaves a note and returns.
final class JavaTlsTransport: ByteTransport, @unchecked Sendable {
    private let id: Int64
    private let calls: AsyncStream<(String, BinaryValue)>.Continuation

    static func open(host: String, port: Int, timeoutMs: Int32) throws -> JavaTlsTransport {
        do {
            let answer = try wait("open", .map(["host": .string(host), "port": .int(Int64(port)), "timeout": .int(Int64(timeoutMs))]))
            guard case .int(let id) = answer else { throw WebSocketError.cannotConnect("\(host):\(port): no answer") }
            return JavaTlsTransport(id)
        } catch let error as PlatformError {
            if error.code == "certificate" { throw WebSocketError.certificate(error.message) }
            throw WebSocketError.cannotConnect("\(host):\(port): \(error.message)")
        }
    }

    private init(_ id: Int64) {
        self.id = id
        let (stream, calls) = AsyncStream<(String, BinaryValue)>.makeStream()
        self.calls = calls
        // One after the other, so that what is sent keeps its order.
        Task.detached {
            for await (name, input) in stream {
                do { _ = try await PlatformBridge.shared.capabilities.invoke("rexanywhere.tls." + name, input) }
                catch { logLine("tls \(name) failed: \(error)") }
            }
        }
    }

    func send(_ bytes: [UInt8]) throws {
        calls.yield(("send", .map(["id": .int(id), "bytes": .bytes(bytes)])))
    }

    func receive(timeoutMs: Int32) throws -> [UInt8]? {
        do {
            let answer = try Self.wait("receive", .map(["id": .int(id), "timeout": .int(Int64(timeoutMs))]))
            if case .bytes(let bytes) = answer { return bytes }
            return nil
        } catch let error as PlatformError {
            throw WebSocketClosed(code: 1006, reason: error.message)
        }
    }

    func hangUp() { calls.yield(("hangUp", .int(id))) }

    func release() {
        calls.yield(("release", .int(id)))
        calls.finish()
    }

    /// The bridge's answer, for a thread that may stand still until it is there.
    private static func wait(_ name: String, _ input: BinaryValue) throws -> BinaryValue {
        let answer = Answer()
        Task.detached {
            do { answer.result = .success(try await PlatformBridge.shared.capabilities.invoke("rexanywhere.tls." + name, input)) }
            catch { answer.result = .failure(error) }
            answer.arrived.signal()
        }
        answer.arrived.wait()
        return try answer.result.get()
    }

    private final class Answer: @unchecked Sendable {
        let arrived = DispatchSemaphore(value: 0)
        var result: Result<BinaryValue, Error> = .success(.null)
    }
}
