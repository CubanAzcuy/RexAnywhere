import Android

/// AES/GCM with a key that never leaves the Android Keystore; the sealed passwords are in a file of the app that no backup takes.
/// The Kotlin half comes with the storage library.
func platformSecrets(app: String) -> any SecretStore { ToldSecrets(inner: LibrarySecrets(app: app)) }

/// Says in logcat (tag RexAnywhere) whether the Keystore took a password, never the password: the app's files can't be looked into
/// from outside, and one it refused stays in the settings file.
struct ToldSecrets: SecretStore {
    let inner: any SecretStore

    func read(_ account: String) throws -> String? { try inner.read(account) }

    func write(_ secret: String, for account: String) throws {
        do {
            try inner.write(secret, for: account)
            tell("keystore: a password was stored")
        } catch {
            tell("keystore: a password was refused: \(error)")
            throw error
        }
    }

    func remove(_ account: String) throws { try inner.remove(account) }

    private func tell(_ message: String) { _ = __android_log_write(4 /* ANDROID_LOG_INFO */, "RexAnywhere", message) }
}
