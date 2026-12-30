/// One message of a WebSocket, whole: fragments are already joined.
public enum WebSocketMessage: Equatable, Sendable {
    case text(String)
    case binary([UInt8])
}

/// Where a WebSocket is opened: a server on the network, or a Unix socket on this computer.
public struct WebSocketAddress: Hashable, Sendable {
    public enum Transport: Hashable, Sendable {
        /// `isSecure`: with TLS, as `wss://` and `https://` are.
        case network(host: String, port: Int, isSecure: Bool)
        case unixSocket(path: String)
    }
    public var transport: Transport
    /// The path of the request, such as `/api/control`.
    public var path: String
    /// What the `Authorization` header says, for a proxy that asks for a sign-in; nil to send none. A secret: never shown or logged.
    public var authorization: String?

    public init(_ transport: Transport, path: String, authorization: String? = nil) {
        self.transport = transport
        self.path = path
        self.authorization = authorization
    }

    /// The `Authorization` header of HTTP's Basic scheme.
    public static func basicAuthorization(user: String, password: String) -> String { "Basic " + Base64.encode(Array("\(user):\(password)".utf8)) }

    /// What the `Host` header says. Over a Unix socket any name works.
    var host: String {
        switch transport {
        case .network(let host, let port, let isSecure):
            let name = host.contains(":") ? "[\(host)]" : host          // an IPv6 address
            return port == (isSecure ? 443 : 80) ? name : "\(name):\(port)"
        case .unixSocket: return "localhost"
        }
    }
}

/// The connection ended. `code` is the WebSocket status the other side gave, or 1006 when it went without saying.
public struct WebSocketClosed: Error, Equatable, Sendable {
    public let code: Int
    public let reason: String

    public init(code: Int, reason: String) {
        self.code = code
        self.reason = reason
    }
}

public enum WebSocketError: Error, Equatable, Sendable {
    /// No such host, nothing listening, no route, or no answer in time.
    case cannotConnect(String)
    /// It answered, but not with a WebSocket: `status` is the HTTP status, `body` what it said.
    case refused(status: Int, body: String)
    case notAWebSocket(String)
    /// The server's certificate did not pass: not trusted, out of date, or for another name. Trying again does not help.
    case certificate(String)
    /// This platform can't open that kind of address yet.
    case unsupported(String)
}

/// An open WebSocket. `messages` ends by throwing `WebSocketClosed`.
public protocol WebSocket: AnyObject, Sendable {
    var messages: AsyncThrowingStream<WebSocketMessage, Error> { get }
    /// Returns once the message is handed to the system. Safe from any thread; messages go out in the order of the calls.
    func send(_ message: WebSocketMessage) throws
    func close()
}

/// Opens WebSockets. The app is given the platform's own (`PlatformWebSockets`), tests a fake.
public protocol WebSocketDialer: Sendable {
    /// `subprotocol` goes in `Sec-WebSocket-Protocol`, and the server must agree to it. `isCompressed` offers `permessage-deflate`;
    /// the server may say no, and the system's own WebSocket doesn't ask.
    func open(_ address: WebSocketAddress, subprotocol: String, isCompressed: Bool) async throws -> any WebSocket
}

public extension WebSocketDialer {
    /// Without compression.
    func open(_ address: WebSocketAddress, subprotocol: String) async throws -> any WebSocket {
        try await open(address, subprotocol: subprotocol, isCompressed: false)
    }
}
