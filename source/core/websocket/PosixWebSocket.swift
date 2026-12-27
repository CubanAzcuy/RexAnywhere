import Foundation

/// A WebSocket written here, over a plain socket: the same code on every platform. No TLS, so `ws://` and Unix sockets only.
public struct PosixWebSockets: WebSocketDialer {
    private let timeoutMs: Int32

    public init(timeoutSeconds: Int = 10) { timeoutMs = Int32(timeoutSeconds * 1000) }

    public func open(_ address: WebSocketAddress, subprotocol: String, isCompressed: Bool) async throws -> any WebSocket {
        let timeoutMs = timeoutMs
        return try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<any WebSocket, Error>) in
            // Its own thread: finding the host and connecting wait in the system.
            Thread.detachNewThread {
                continuation.resume(with: Result { try Self.connect(address, subprotocol, isCompressed, timeoutMs) })
            }
        }
    }

    private static func connect(_ address: WebSocketAddress, _ subprotocol: String, _ isCompressed: Bool, _ timeoutMs: Int32) throws -> any WebSocket {
        let fd: Int32
        switch address.transport {
        case .network(_, _, isSecure: true): throw WebSocketError.unsupported("https addresses can't be opened on this platform yet")
        case .network(let host, let port, isSecure: false): fd = try Posix.connect(host: host, port: port, timeoutMs: timeoutMs)
        case .unixSocket(let path): fd = try Posix.connect(unixSocket: path, timeoutMs: timeoutMs)
        }
        do {
            let handshake = Handshake(address, subprotocol: subprotocol, keyBytes: (0..<16).map { _ in UInt8.random(in: 0...255) },
                                      offersCompression: isCompressed)
            try Posix.send(fd, handshake.request)
            var received: [UInt8] = []
            while true {
                guard let bytes = try Posix.receive(fd, timeoutMs: timeoutMs) else { throw WebSocketError.cannotConnect("no answer") }
                guard !bytes.isEmpty else { throw WebSocketError.cannotConnect("the server closed the connection") }
                received += bytes
                if let answer = try handshake.answer(in: received) {
                    if isCompressed { logLine("\(address.path): compression \(answer.isCompressed ? "on" : "off")") }
                    return PosixWebSocket(fd, alreadyReceived: answer.rest, isCompressed: answer.isCompressed)
                }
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
    let isCompressed: Bool
    private let fd: Int32
    private let lock = NSLock()             // for sending, and for `isOpen`
    private var isOpen = true
    private let countLock = NSLock()
    private var received = 0, sent = 0

    /// The bytes of frames that have gone over the socket, without the handshake: what compression saves shows here.
    var wireBytes: (received: Int, sent: Int) { countLock.withLock { (received, sent) } }

    init(_ fd: Int32, alreadyReceived: [UInt8], isCompressed: Bool) {
        self.fd = fd
        self.isCompressed = isCompressed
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
        var assembler = MessageAssembler(isCompressed: isCompressed), bytes: [UInt8]? = first
        do {
            while let received = bytes {
                countLock.withLock { self.received += received.count }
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
        try write(Frame.carrying(message, compressing: isCompressed))
    }

    private func write(_ frame: Frame) throws {
        let bytes = frame.encoded(maskedWith: (0..<4).map { _ in UInt8.random(in: 0...255) })
        try lock.withLock {
            guard isOpen else { throw WebSocketClosed(code: 1006, reason: "the connection is closed") }
            try Posix.send(fd, bytes)
            countLock.withLock { sent += bytes.count }
        }
    }

    func close() {
        try? write(Frame(opcode: .close, payload: [0x03, 0xE8]))         // 1000: done
        lock.withLock { if isOpen { Posix.hangUp(fd) } }
    }
}
