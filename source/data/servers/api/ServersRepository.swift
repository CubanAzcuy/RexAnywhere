/// A Rex server the person has connected to.
public struct SavedServer: Hashable, Sendable, Codable, Identifiable {
    /// As it was typed, such as `https://rex.my-tailnet.ts.net`.
    public var address: String
    /// What the person calls it; empty to show the address.
    public var name: String

    public init(address: String, name: String = "") {
        self.address = address
        self.name = name
    }

    public var id: String { address }
    public var title: String { name.isEmpty ? address : name }
}

/// The servers this device knows and what is set about them, kept until the app is removed. Main thread only; what can be read is state.
public protocol ServersRepository: AnyObject {
    var all: [SavedServer] { get }
    /// The address the app is connected to, or was when it last ran.
    var current: String? { get }
    /// Adds it, or replaces the one with the same address.
    func save(_ server: SavedServer)
    func remove(_ server: SavedServer)
    func setCurrent(_ address: String?)

    /// Whether to tell with a notification that a terminal waits. On until the person turns it off.
    var notifiesWhenWaiting: Bool { get }
    func setNotifiesWhenWaiting(_ notifies: Bool)
    /// The system's question about notifications is put once.
    var askedForNotifications: Bool { get }
    func setAskedForNotifications()
    /// Called after each change. For one listener.
    var onChange: (() -> Void)? { get set }
}
