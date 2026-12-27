/// Ours, over a plain socket. `https` addresses need TLS, which isn't here yet.
public struct PlatformWebSockets: WebSocketDialer {
    public init() {}

    public func open(_ address: WebSocketAddress, subprotocol: String, isCompressed: Bool) async throws -> any WebSocket {
        try await PosixWebSockets().open(address, subprotocol: subprotocol, isCompressed: isCompressed)
    }
}
