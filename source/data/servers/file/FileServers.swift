import DataServersApi
import Foundation
import SwiftMultiplatformRuntime

/// The saved servers in one file, `servers.json`, of the folder it is given: the terminal's own, never the desktop app's settings.
/// Written at each change, whole, so that a file half written is never read. An address may hold a proxy's password (there is no
/// keystore here), so only its owner may read the file.
public final class FileServers: ServersRepository, @unchecked Sendable {
    private struct Saved: Codable, Equatable {
        var servers: [SavedServer] = []
        var current: String?
    }

    public static let fileName = "servers.json"

    private let path: String
    private let saved: MutableState<Saved>
    public var onChange: (() -> Void)?

    public init(folder: String) {
        path = URL(fileURLWithPath: folder).appendingPathComponent(Self.fileName).path
        let data = FileManager.default.contents(atPath: path) ?? Data()
        saved = mutableStateOf((try? JSONDecoder().decode(Saved.self, from: data)) ?? Saved())
    }

    public var all: [SavedServer] { saved.value.servers }
    public var current: String? { saved.value.current }

    public func save(_ server: SavedServer) {
        write { $0.servers = $0.servers.filter { $0.address != server.address } + [server] }
    }

    public func remove(_ server: SavedServer) {
        write {
            $0.servers.removeAll { $0.address == server.address }
            if $0.current == server.address { $0.current = nil }
        }
    }

    public func setCurrent(_ address: String?) { write { $0.current = address } }

    // A terminal sends no notifications: nothing of these is kept, and the question is never put.
    public var notifiesWhenWaiting: Bool { false }
    public func setNotifiesWhenWaiting(_ notifies: Bool) {}
    public var askedForNotifications: Bool { true }
    public func setAskedForNotifications() {}
    public var areNotificationsBlocked: Bool { false }
    public func setNotificationsBlocked(_ blocked: Bool) {}

    private func write(_ change: (inout Saved) -> Void) {
        var next = saved.value
        change(&next)
        guard next != saved.value else { return }
        saved.value = next
        onChange?()
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        guard let data = try? encoder.encode(next) else { return }
        try? data.write(to: URL(fileURLWithPath: path), options: .atomic)
        try? FileManager.default.setAttributes([.posixPermissions: 0o600], ofItemAtPath: path)
    }
}
