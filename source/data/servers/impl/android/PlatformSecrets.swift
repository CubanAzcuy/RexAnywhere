/// AES/GCM with a key that never leaves the Android Keystore; the sealed passwords are in a file of the app that no backup takes.
/// The Kotlin half comes with the storage library.
func platformSecrets(app: String) -> any SecretStore { LibrarySecrets(app: app) }
