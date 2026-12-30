import DataServersApi
import Foundation
import SafeDI
import SwiftMultiplatformRuntime
import SwiftMultiplatformStorage

/// In the app's settings file.
@Instantiable(fulfillingAdditionalTypes: [ServersRepository.self])
public final class StoredServers: ServersRepository, Instantiable, @unchecked Sendable {
    private struct Saved: Codable, Equatable {
        var servers: [SavedServer] = []
        var current: String?
        // Optional, so that a file written before they were there is still read.
        var notifies: Bool?
        var asked: Bool?
    }
    private static let key = stringPreferencesKey("servers")

    private let store: PreferencesStore?
    private let saved: MutableState<Saved>

    public init() {
        store = try? PreferencesStore.open(AppDirectories.standard(app: "dev.rexanywhere.app").data + "/settings")
        // Read at once, so the first frame already knows where to connect.
        let text = store?.data[Self.key] ?? ""
        saved = mutableStateOf((try? JSONDecoder().decode(Saved.self, from: Data(text.utf8))) ?? Saved())
    }

    public var all: [SavedServer] { saved.value.servers }
    public var current: String? { saved.value.current }

    public func save(_ server: SavedServer) {
        // One typed again with another password takes the old one's place.
        write { $0.servers = $0.servers.filter { $0.shown != server.shown } + [server] }
    }

    public func remove(_ server: SavedServer) {
        write {
            $0.servers.removeAll { $0.address == server.address }
            if $0.current == server.address { $0.current = nil }
        }
    }

    public func setCurrent(_ address: String?) { write { $0.current = address } }

    public var notifiesWhenWaiting: Bool { saved.value.notifies ?? true }
    public func setNotifiesWhenWaiting(_ notifies: Bool) { write { $0.notifies = notifies } }
    public var askedForNotifications: Bool { saved.value.asked ?? false }
    public func setAskedForNotifications() { write { $0.asked = true } }
    private let blocked = mutableStateOf(false)
    public var areNotificationsBlocked: Bool { blocked.value }
    public func setNotificationsBlocked(_ isBlocked: Bool) { if blocked.value != isBlocked { blocked.value = isBlocked } }
    public var onChange: (() -> Void)?

    private func write(_ change: (inout Saved) -> Void) {
        var next = saved.value
        change(&next)
        guard next != saved.value else { return }
        saved.value = next
        onChange?()
        guard let store, let data = try? JSONEncoder().encode(next) else { return }
        let text = String(decoding: data, as: UTF8.self)
        Task { _ = try? await store.edit { $0[Self.key] = text } }
    }
}
