/// Ours: over a plain socket, and for `https` addresses over the system's OpenSSL.
public struct PlatformWebSockets: WebSocketDialer {
    public init() {}

    public func open(_ address: WebSocketAddress, subprotocol: String, isCompressed: Bool) async throws -> any WebSocket {
        try await PosixWebSockets(secure: { try OpenSslTransport.open(host: $0, port: $1, timeoutMs: $2) })
            .open(address, subprotocol: subprotocol, isCompressed: isCompressed)
    }
}
