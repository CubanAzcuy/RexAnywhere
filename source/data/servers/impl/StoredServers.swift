import DataServersApi
import Foundation
import SafeDI
import SwiftMultiplatformRuntime
import SwiftMultiplatformStorage

/// In the app's settings file, the passwords in the system's keystore. An address here has its password when one is known.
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

    private static let app = "dev.rexanywhere.app"

    private let store: PreferencesStore?
    private let secrets: any SecretStore
    private let saved: MutableState<Saved>

    public init() {
        store = try? PreferencesStore.open(AppDirectories.standard(app: Self.app).data + "/settings")
        secrets = platformSecrets(app: Self.app)
        // Read at once, so the first frame already knows where to connect.
        let written = Self.decoded(store)
        saved = mutableStateOf(Self.restored(written, secrets))
        removePasswords(from: written)
    }

    /// For tests: a settings file and a keystore of their own.
    init(settings path: String, secrets: any SecretStore) {
        store = try? PreferencesStore.open(path)
        self.secrets = secrets
        let written = Self.decoded(store)
        saved = mutableStateOf(Self.restored(written, secrets))
        removePasswords(from: written)
    }

    public var all: [SavedServer] { saved.value.servers }
    public var current: String? { saved.value.current }

    public func save(_ server: SavedServer) {
        // A keystore that refuses it, or a keyring question that was cancelled, leaves the password in the settings file (see withoutKeptPasswords).
        if let password = server.password { try? secrets.write(password, for: server.shown) }
        else { try? secrets.remove(server.shown) }
        // One typed again with another password takes the old one's place.
        write { $0.servers = $0.servers.filter { $0.shown != server.shown } + [server] }
    }

    public func remove(_ server: SavedServer) {
        write {
            $0.servers.removeAll { $0.address == server.address }
            if $0.current == server.address { $0.current = nil }
        }
        if !all.contains(where: { $0.shown == server.shown }) { try? secrets.remove(server.shown) }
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
        persist(next)
    }

    private func persist(_ next: Saved) {
        guard let store, let data = try? JSONEncoder().encode(withoutKeptPasswords(next)) else { return }
        let text = String(decoding: data, as: UTF8.self)
        Task { _ = try? await store.edit { $0[Self.key] = text } }
    }

    /// An earlier version wrote the password into the file: it is written again without it.
    private func removePasswords(from written: Saved) {
        if withoutKeptPasswords(written) != written { persist(saved.value) }
    }

    /// As it goes into the file: without the passwords the keystore has. One it refused, as the Keychain does for an app signed
    /// without the right to it, stays in the file, or it would be gone at the next start.
    private func withoutKeptPasswords(_ saved: Saved) -> Saved {
        var next = saved
        next.servers = saved.servers.map { isKept($0) ? SavedServer(address: $0.shown, name: $0.name) : $0 }
        next.current = saved.current.map { isKept(SavedServer(address: $0)) ? SavedServer(address: $0).shown : $0 }
        return next
    }

    private func isKept(_ server: SavedServer) -> Bool {
        guard let password = server.password else { return true }
        return (try? secrets.read(server.shown)) == password
    }

    private static func decoded(_ store: PreferencesStore?) -> Saved {
        let text = store?.data[key] ?? ""
        return (try? JSONDecoder().decode(Saved.self, from: Data(text.utf8))) ?? Saved()
    }

    /// What was written, with the passwords of the keystore. One still in the file goes into the keystore.
    private static func restored(_ written: Saved, _ secrets: any SecretStore) -> Saved {
        var next = written
        next.servers = written.servers.map { restored($0, secrets) }
        next.current = written.current.map { current in
            let account = SavedServer(address: current).shown
            return next.servers.first { $0.shown == account }?.address ?? current
        }
        return next
    }

    private static func restored(_ server: SavedServer, _ secrets: any SecretStore) -> SavedServer {
        if let password = server.password {
            try? secrets.write(password, for: server.shown)
            return server
        }
        guard let password = try? secrets.read(server.shown) else { return server }
        return server.withPassword(password)
    }
}
