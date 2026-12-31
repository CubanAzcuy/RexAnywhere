/// The Keychain: a generic password for each account, with the app as its service, on this device only.
func platformSecrets(app: String) -> any SecretStore { LibrarySecrets(app: app) }
