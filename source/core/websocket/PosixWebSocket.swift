import Foundation

/// A WebSocket written here, over a plain socket: the same code on every platform. No TLS, so `ws://` and Unix sockets only.
public struct PosixWebSockets: WebSocketDialer {
    private let timeoutMs: Int32

    public init(timeoutSeconds: Int = 10) { timeoutMs = Int32(timeoutSeconds * 1000) }

    public func open(_ address: WebSocketAddress, subprotocol: String) async throws -> any WebSocket {
        let timeoutMs = timeoutMs
        return try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<any WebSocket, Error>) in
            // Its own thread: finding the host and connecting wait in the system.
            Thread.detachNewThread {
                continuation.resume(with: Result { try Self.connect(address, subprotocol, timeoutMs) })
            }
        }
    }

    private static func connect(_ address: WebSocketAddress, _ subprotocol: String, _ timeoutMs: Int32) throws -> any WebSocket {
        let fd: Int32
        switch address.transport {
        case .network(_, _, isSecure: true): throw WebSocketError.unsupported("https addresses can't be opened on this platform yet")
        case .network(let host, let port, isSecure: false): fd = try Posix.connect(host: host, port: port, timeoutMs: timeoutMs)
        case .unixSocket(let path): fd = try Posix.connect(unixSocket: path, timeoutMs: timeoutMs)
        }
        do {
            let handshake = Handshake(address, subprotocol: subprotocol, keyBytes: (0..<16).map { _ in UInt8.random(in: 0...255) })
            try Posix.send(fd, handshake.request)
            var received: [UInt8] = []
            while true {
                guard let bytes = try Posix.receive(fd, timeoutMs: timeoutMs) else { throw WebSocketError.cannotConnect("no answer") }
                guard !bytes.isEmpty else { throw WebSocketError.cannotConnect("the server closed the connection") }
                received += bytes
                if let rest = try handshake.rest(afterHeadIn: received) { return PosixWebSocket(fd, alreadyReceived: rest) }
                guard received.count < 65536 else { throw WebSocketError.notAWebSocket("the answer has no end") }
            }
        } catch {
            Posix.release(fd)
            throw error
        }
    }
}

final class PosixWebSocket: WebSocket, @unchecked Sendable {
    let messages: AsyncThrowingStream<WebSocketMessage, Error>
    private let fd: Int32
    private let lock = NSLock()             // for sending, and for `isOpen`
    private var isOpen = true

    init(_ fd: Int32, alreadyReceived: [UInt8]) {
        self.fd = fd
        let (messages, continuation) = AsyncThrowingStream<WebSocketMessage, Error>.makeStream()
        self.messages = messages
        // Its own thread, which waits in the system for what comes. It owns the descriptor and releases it at the end.
        Thread.detachNewThread { [self] in
            continuation.finish(throwing: read(alreadyReceived, into: continuation))
            lock.withLock { isOpen = false }
            Posix.release(fd)
        }
    }

    /// Reads until the connection ends, and returns why it did.
    private func read(_ first: [UInt8], into continuation: AsyncThrowingStream<WebSocketMessage, Error>.Continuation) -> Error {
        var assembler = MessageAssembler(), bytes: [UInt8]? = first
        do {
            while let received = bytes {
                for output in try assembler.add(received) {
                    switch output {
                    case .message(let message): continuation.yield(message)
                    case .reply(let frame): try? write(frame)
                    case .closed(let closed): return closed
                    }
                }
                bytes = try Posix.receive(fd)
                if bytes?.isEmpty == true { return WebSocketClosed(code: 1006, reason: "the connection was lost") }
            }
            return WebSocketClosed(code: 1006, reason: "the connection was lost")
        } catch { return error }
    }

    func send(_ message: WebSocketMessage) throws {
        switch message {
        case .text(let text): try write(Frame(opcode: .text, payload: Array(text.utf8)))
        case .binary(let bytes): try write(Frame(opcode: .binary, payload: bytes))
        }
    }

    private func write(_ frame: Frame) throws {
        let bytes = frame.encoded(maskedWith: (0..<4).map { _ in UInt8.random(in: 0...255) })
        try lock.withLock {
            guard isOpen else { throw WebSocketClosed(code: 1006, reason: "the connection is closed") }
            try Posix.send(fd, bytes)
        }
    }

    func close() {
        try? write(Frame(opcode: .close, payload: [0x03, 0xE8]))         // 1000: done
        lock.withLock { if isOpen { Posix.hangUp(fd) } }
    }
}
