import DataServersApi
@testable import DataServersImpl
import Foundation
import SwiftMultiplatformStorage
import XCTest

/// A keystore in memory. While `fails` it refuses everything.
final class FakeSecrets: SecretStore, @unchecked Sendable {
    struct Refused: Error {}
    var values: [String: String] = [:]
    var fails = false

    func read(_ account: String) throws -> String? {
        if fails { throw Refused() }
        return values[account]
    }
    func write(_ secret: String, for account: String) throws {
        if fails { throw Refused() }
        values[account] = secret
    }
    func remove(_ account: String) throws {
        if fails { throw Refused() }
        values[account] = nil
    }
}

final class StoredServersTests: XCTestCase {
    private let path = NSTemporaryDirectory() + "servers-" + UUID().uuidString + "/settings"
    private let secrets = FakeSecrets()
    private let account = "https://user@host.example/rex"
    private let server = SavedServer(address: "https://user:secret@host.example/rex")

    func testAPassword_goesIntoTheKeystore_notIntoTheSettings() async throws {
        let servers = open()
        servers.save(server)
        _ = try await settings { !$0.servers.isEmpty }       // each write is a task of its own: not to overtake the first
        servers.setCurrent(server.address)

        let written = try await settings { $0.current != nil }
        XCTAssertEqual(written.servers.map(\.address), [account])
        XCTAssertEqual(written.current, account)
        XCTAssertEqual(secrets.values, [account: "secret"])
        XCTAssertEqual(servers.all, [server], "the app still connects with it")

        let again = open()
        XCTAssertEqual(again.all, [server])
        XCTAssertEqual(again.current, server.address)
    }

    func testAnOldEntry_isMigrated() async throws {
        try await writeOld()

        let servers = open()
        XCTAssertEqual(servers.all, [server])
        XCTAssertEqual(servers.current, server.address)
        XCTAssertEqual(secrets.values, [account: "secret"])
        let written = try await settings { $0.current == self.account }
        XCTAssertEqual(written.servers.map(\.address), [account])
    }

    func testSavedAgain_thePasswordIsReplaced() {
        let servers = open()
        servers.save(server)
        servers.save(SavedServer(address: "https://user:other@host.example/rex"))

        XCTAssertEqual(servers.all.map(\.address), ["https://user:other@host.example/rex"])
        XCTAssertEqual(secrets.values, [account: "other"])
    }

    func testARemovedServer_losesItsSecret() {
        let servers = open()
        servers.save(server)
        servers.remove(server)

        XCTAssertEqual(servers.all, [])
        XCTAssertEqual(secrets.values, [:])
    }

    func testAKeystoreThatFails_keepsTheServer_andItsPasswordInTheFile() async throws {
        try await writeOld()
        secrets.fails = true

        let servers = open()
        XCTAssertEqual(servers.all, [server])
        // The password the keystore refused stays where it was, or the next start would not have it.
        servers.setNotifiesWhenWaiting(false)
        try await Task.sleep(for: .milliseconds(200))
        let written = try await settings { _ in true }
        XCTAssertEqual(written.servers.map(\.address), [server.address])
        XCTAssertEqual(written.current, server.address)
    }

    private struct Written: Decodable {
        var servers: [SavedServer]
        var current: String?
    }

    private func open() -> StoredServers { StoredServers(settings: path, secrets: secrets) }

    /// The settings file as the version before this one left it.
    private func writeOld() async throws {
        let text = #"{"servers":[{"address":"https://user:secret@host.example/rex","name":""}],"current":"https://user:secret@host.example/rex"}"#
        try await PreferencesStore.open(path).edit { $0[stringPreferencesKey("servers")] = text }
    }

    /// What is in the settings, once it holds `isIt`. Writing takes a moment.
    private func settings(where isIt: (Written) -> Bool) async throws -> Written {
        for _ in 0 ..< 600 {
            let text = try PreferencesStore.open(path).data[stringPreferencesKey("servers")] ?? ""
            if let written = try? JSONDecoder().decode(Written.self, from: Data(text.utf8)), isIt(written) { return written }
            try await Task.sleep(for: .milliseconds(5))
        }
        XCTFail("That was not written")
        throw CancellationError()
    }
}
