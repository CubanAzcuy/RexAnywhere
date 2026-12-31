import Foundation
import SwiftMultiplatformStorage

/// Where passwords are, by account: a server's address without its password. `platformSecrets` is in the platform's folder.
protocol SecretStore: Sendable {
    /// Nil when there is none.
    func read(_ account: String) throws -> String?
    func write(_ secret: String, for account: String) throws
    func remove(_ account: String) throws
}

/// The storage library's secrets: the Keychain, a key of the Android Keystore, or on Linux a file only this user can read. Its calls are
/// `async` and the servers are read before the first frame, so the caller stands still until the answer is there.
struct LibrarySecrets: SecretStore {
    let app: String

    func read(_ account: String) throws -> String? {
        let storage = try PlatformStorage.secrets(app: app)
        return try wait { try await storage.get(account) }.map { String(decoding: $0, as: UTF8.self) }
    }

    func write(_ secret: String, for account: String) throws {
        let storage = try PlatformStorage.secrets(app: app)
        try wait { try await storage.set([UInt8](secret.utf8), for: account) }
    }

    func remove(_ account: String) throws {
        let storage = try PlatformStorage.secrets(app: app)
        try wait { try await storage.delete(account) }
    }

    /// The library works on a queue of its own, never on the main thread, so waiting here for it ends.
    private func wait<Value: Sendable>(_ work: @escaping @Sendable () async throws -> Value) throws -> Value {
        let answer = Answer<Value>()
        Task.detached {
            do { answer.result = .success(try await work()) }
            catch { answer.result = .failure(error) }
            answer.arrived.signal()
        }
        answer.arrived.wait()
        return try answer.result!.get()
    }

    private final class Answer<Value>: @unchecked Sendable {
        let arrived = DispatchSemaphore(value: 0)
        var result: Result<Value, Error>?
    }
}
