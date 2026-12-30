import Foundation

/// iPhone, iPad, Mac and Apple TV: the system's WebSocket for `https` addresses, which need TLS, and ours for the rest.
public struct PlatformWebSockets: WebSocketDialer {
    public init() {}

    public func open(_ address: WebSocketAddress, subprotocol: String, isCompressed: Bool) async throws -> any WebSocket {
        guard case .network(let host, let port, isSecure: true) = address.transport else {
            return try await PosixWebSockets().open(address, subprotocol: subprotocol, isCompressed: isCompressed)
        }
        guard let url = URL(string: "wss://\(host.contains(":") ? "[\(host)]" : host):\(port)\(address.path)") else { throw WebSocketError.cannotConnect("\(host) is not an address") }
        let task: URLSessionWebSocketTask
        if let authorization = address.authorization {
            // A request, to set the header: then the subprotocol is a header of it too.
            var request = URLRequest(url: url)
            request.setValue(authorization, forHTTPHeaderField: "Authorization")
            request.setValue(subprotocol, forHTTPHeaderField: "Sec-WebSocket-Protocol")
            task = URLSession.shared.webSocketTask(with: request)
        } else {
            task = URLSession.shared.webSocketTask(with: url, protocols: [subprotocol])
        }
        let socket = SystemWebSocket(task)
        try await socket.open()
        return socket
    }
}

final class SystemWebSocket: WebSocket, @unchecked Sendable {
    let messages: AsyncThrowingStream<WebSocketMessage, Error>
    private let task: URLSessionWebSocketTask
    private let continuation: AsyncThrowingStream<WebSocketMessage, Error>.Continuation
    private let lock = NSLock()
    private var waiting: [WebSocketMessage] = []
    private var isSending = false

    init(_ task: URLSessionWebSocketTask) {
        self.task = task
        (messages, continuation) = AsyncThrowingStream<WebSocketMessage, Error>.makeStream()
        task.maximumMessageSize = 16 * 1024 * 1024
    }

    /// The system says nothing when the connection is up, so a ping asks.
    func open() async throws {
        task.resume()
        do {
            try await withCheckedThrowingContinuation { (answered: CheckedContinuation<Void, Error>) in
                task.sendPing { if let error = $0 { answered.resume(throwing: error) } else { answered.resume() } }
            }
        } catch {
            let status = (task.response as? HTTPURLResponse)?.statusCode
            task.cancel()
            // A proxy that wants a sign-in: told by its status, as on the other platforms.
            if status == 401 || status == 403 { throw WebSocketError.refused(status: status ?? 401, body: "") }
            if (error as? URLError)?.code == .userAuthenticationRequired { throw WebSocketError.refused(status: 401, body: "") }
            throw WebSocketError.cannotConnect(error.localizedDescription)
        }
        receive()
    }

    private func receive() {
        task.receive { [self] result in
            switch result {
            case .success(.string(let text)): continuation.yield(.text(text))
            case .success(.data(let data)): continuation.yield(.binary(Array(data)))
            case .success: break
            case .failure(let error):
                let code = task.closeCode == .invalid ? 1006 : task.closeCode.rawValue
                let reason = task.closeReason.map { String(decoding: $0, as: UTF8.self) } ?? error.localizedDescription
                continuation.finish(throwing: WebSocketClosed(code: code, reason: reason))
                return
            }
            receive()
        }
    }

    /// One at a time, so they leave in the order they were given.
    func send(_ message: WebSocketMessage) throws {
        guard task.state == .running else { throw WebSocketClosed(code: 1006, reason: "the connection is closed") }
        let isFirst = lock.withLock {
            waiting.append(message)
            defer { isSending = true }
            return !isSending
        }
        if isFirst { sendNext() }
    }

    private func sendNext() {
        let next: WebSocketMessage? = lock.withLock {
            if waiting.isEmpty { isSending = false }
            return waiting.isEmpty ? nil : waiting.removeFirst()
        }
        switch next {
        case .text(let text): task.send(.string(text)) { [self] _ in sendNext() }
        case .binary(let bytes): task.send(.data(Data(bytes))) { [self] _ in sendNext() }
        case nil: break
        }
    }

    func close() { task.cancel(with: .normalClosure, reason: nil) }
}
