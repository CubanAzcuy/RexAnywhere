import CoreRex
import CoreWebSocket
import SafeDI

// How SafeDI makes what comes from elsewhere.

@Instantiable(fulfillingAdditionalTypes: [WebSocketDialer.self])
extension PlatformWebSockets: @retroactive Instantiable {
    public static func instantiate() -> PlatformWebSockets { PlatformWebSockets() }
}

@Instantiable
extension RexClient: @retroactive Instantiable {
    /// What the server's list of clients says about this app. The platform's name is from its folder: android, apple or linux.
    public static func instantiate() -> RexClient { RexClient(name: "RexAnywhere", version: "0.1", platform: rexPlatformName) }
}
