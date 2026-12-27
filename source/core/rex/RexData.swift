import CoreWebSocket
import Foundation

/// A data connection of the Rex protocol (`rex.data.bytes.v1`): the bytes of one upload, on a WebSocket of their own, which a ticket from
/// the control connection opens.
public enum RexData {
    static let subprotocol = "rex.data.bytes.v1"
    /// The most one message holds.
    static let chunk = 65536

    /// Sends `bytes` with `ticket`. Returns once the server says it has them all; `progress` hears how many are on their way.
    public static func send(_ bytes: [UInt8], ticket: String, to endpoint: RexEndpoint, _ dialer: any WebSocketDialer,
                            progress: (Int) async -> Void) async throws {
        guard let key = ticketBytes(ticket) else { throw failure("The server's ticket makes no sense.") }
        let socket = try await dialer.open(endpoint.address("/api/data"), subprotocol: subprotocol)
        let watchdog = Watchdog(socket)
        defer {
            watchdog.stop()
            socket.close()
        }
        var incoming = socket.messages.makeAsyncIterator()
        try socket.send(.binary([0x01] + key))
        watchdog.start(seconds: 15)
        try await welcome(&incoming)
        watchdog.stop()

        var sent = 0, isComplete = false
        do {
            while sent < bytes.count {
                try Task.checkCancellation()
                let end = min(sent + chunk, bytes.count)
                try socket.send(.binary(Array(bytes[sent..<end])))
                sent = end
                await progress(sent)
            }
            try socket.send(.binary([]))            // our half is closed
            isComplete = true
        } catch is WebSocketClosed {}               // the server's close says why: read it below
        // Some sockets only queue what is sent, so a big file gets longer: as if at 50 kB a second.
        watchdog.start(seconds: 60 + bytes.count / 50_000)
        do {
            while try await incoming.next() != nil {}
            throw failure("The connection was lost.")
        } catch let closed as WebSocketClosed {
            guard !watchdog.didFire else { throw failure("The server didn't answer in time.") }
            guard isComplete, closed.code == 1000 else {
                let why = closed.reason.isEmpty ? "status \(closed.code)" : "\(closed.reason), status \(closed.code)"
                throw failure("The server didn't take the file (\(why)).")
            }
        }
    }

    /// Waits for the server's WELCOME. Empty messages, its early half-close, say nothing.
    private static func welcome(_ incoming: inout AsyncThrowingStream<WebSocketMessage, Error>.Iterator) async throws {
        do {
            while let message = try await incoming.next() {
                guard case .binary(let bytes) = message, let first = bytes.first else { continue }
                if first == 0x81 { return }
                if first == 0x82 { throw failure(refusal(bytes.count > 1 ? bytes[1] : 0)) }
                throw failure("The server's answer makes no sense.")
            }
        } catch is WebSocketClosed {}
        throw failure("The server closed the upload without an answer.")
    }

    static func refusal(_ reason: UInt8) -> String {
        switch reason {
        case 0x01: "The server no longer knows this upload. Try again."
        case 0x03: "The server can't take the upload right now."
        case 0x05: "The upload started too late. Try again."
        case 0x06: "The server failed to take the upload."
        case 0x07: "The server doesn't speak this app's upload protocol."
        default: "The server refused the upload (reason \(reason))."
        }
    }

    /// The 16 bytes of a ticket, which is base64url without padding.
    static func ticketBytes(_ ticket: String) -> [UInt8]? {
        var text = ticket.replacingOccurrences(of: "-", with: "+").replacingOccurrences(of: "_", with: "/")
        while text.count % 4 != 0 { text += "=" }
        guard let data = Data(base64Encoded: text), data.count == 16 else { return nil }
        return Array(data)
    }

    private static func failure(_ message: String) -> RexFailure { RexFailure(code: "upload_failed", message: message, status: 500) }
}

/// Closes a socket that stays silent too long, so that nothing waits for ever.
private final class Watchdog: @unchecked Sendable {
    private let socket: any WebSocket
    private let lock = NSLock()
    private var task: Task<Void, Never>?
    private var fired = false

    var didFire: Bool { lock.withLock { fired } }

    init(_ socket: any WebSocket) { self.socket = socket }

    func start(seconds: Int) {
        stop()
        task = Task.detached { [self] in
            try? await Task.sleep(nanoseconds: UInt64(seconds) * 1_000_000_000)
            guard !Task.isCancelled else { return }
            lock.withLock { fired = true }
            socket.close()
        }
    }

    func stop() {
        task?.cancel()
        task = nil
    }
}
