import Foundation

/// A Rex server the person has connected to.
public struct SavedServer: Hashable, Sendable, Codable, Identifiable {
    /// As it was typed, such as `https://rex.my-tailnet.ts.net`.
    public var address: String
    /// What the person calls it; empty to show the host.
    public var name: String

    public init(address: String, name: String = "") {
        self.address = address
        self.name = name
    }

    public var id: String { address }
    public var title: String { name.isEmpty ? host : name }

    /// The address as a person may see it: a password is left out, its user name stays.
    public var shown: String {
        guard let range = passwordRange else { return address }
        var shown = address
        shown.removeSubrange(range)
        return shown
    }

    /// The password as it is written in the address; nil when there is none, or an empty one.
    public var password: String? {
        guard let range = passwordRange, address[range].count > 1 else { return nil }
        return String(address[range].dropFirst())
    }

    /// With `password`, written as in an address, after the user name. Unchanged without a user name, or when it has one already.
    public func withPassword(_ password: String) -> SavedServer {
        guard let at = accountEnd, passwordRange == nil else { return self }
        var server = self
        server.address.insert(contentsOf: ":" + password, at: at)
        return server
    }

    /// Where the `@` after the account is.
    private var accountEnd: String.Index? {
        if address.hasPrefix("unix://") || address.hasPrefix("/") { return nil }
        let start = address.range(of: "://")?.upperBound ?? address.startIndex
        return address[start...].prefix { $0 != "/" && $0 != "?" && $0 != "#" }.lastIndex(of: "@")
    }

    /// The password and the colon before it.
    private var passwordRange: Range<String.Index>? {
        guard let at = accountEnd else { return nil }
        let start = address.range(of: "://")?.upperBound ?? address.startIndex
        guard let colon = address[start..<at].firstIndex(of: ":") else { return nil }
        return colon..<at
    }

    /// The machine of the address, without scheme, account, port and path. A socket's path is a server on this computer.
    public var host: String {
        if address.hasPrefix("unix://") || address.hasPrefix("/") { return "This computer" }
        var rest = Substring(address)
        if let scheme = address.range(of: "://") { rest = address[scheme.upperBound...] }
        rest = rest.prefix { $0 != "/" && $0 != "?" && $0 != "#" }
        if let at = rest.lastIndex(of: "@") { rest = rest[rest.index(after: at)...] }
        if rest.hasPrefix("[") { rest = rest.dropFirst().prefix { $0 != "]" } }
        else if let colon = rest.lastIndex(of: ":") { rest = rest[..<colon] }
        return rest.isEmpty ? address : String(rest)
    }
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
    /// The system's question about notifications is put until the person has answered it.
    var askedForNotifications: Bool { get }
    func setAskedForNotifications()
    /// The system does not let the app notify, whatever its own setting says. Not kept: the app looks each time it runs.
    var areNotificationsBlocked: Bool { get }
    func setNotificationsBlocked(_ blocked: Bool)
    /// Called after each change. For one listener.
    var onChange: (() -> Void)? { get set }
}
