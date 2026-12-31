import Foundation

/// The desktop's keyring, by `secret-tool` of libsecret. Where that is not installed, the storage library's file beside the settings:
/// NOT encrypted, only its permissions (0600) protect it.
func platformSecrets(app: String) -> any SecretStore { SecretToolSecrets(service: app, file: LibrarySecrets(app: app)) }

struct SecretToolSecrets: SecretStore {
    let service: String
    let file: any SecretStore

    struct Refused: Error { let status: Int32 }

    func read(_ account: String) throws -> String? {
        if let tool = Self.find("secret-tool") {
            let answer = try run(tool, ["lookup"] + attributes(account))
            if answer.status == 0 { return answer.output }
        }
        // Not in the keyring: it may have been saved while there was no `secret-tool`.
        return try file.read(account)
    }

    func write(_ secret: String, for account: String) throws {
        guard let tool = Self.find("secret-tool") else { return try file.write(secret, for: account) }
        // The secret goes in on its input: arguments can be read by other programs.
        let answer = try run(tool, ["store", "--label=RexAnywhere \(account)"] + attributes(account), input: secret)
        guard answer.status == 0 else { throw Refused(status: answer.status) }
        try file.remove(account)
    }

    func remove(_ account: String) throws {
        if let tool = Self.find("secret-tool") { _ = try run(tool, ["clear"] + attributes(account)) }
        try file.remove(account)
    }

    private func attributes(_ account: String) -> [String] { ["service", service, "account", account] }

    private func run(_ program: String, _ arguments: [String], input: String = "") throws -> (status: Int32, output: String) {
        let process = Process(), standardInput = Pipe(), output = Pipe()
        process.executableURL = URL(fileURLWithPath: program)
        process.arguments = arguments
        process.standardInput = standardInput
        process.standardOutput = output
        let ended = DispatchSemaphore(value: 0)
        process.terminationHandler = { _ in ended.signal() }
        try process.run()
        try standardInput.fileHandleForWriting.write(contentsOf: Data(input.utf8))
        try standardInput.fileHandleForWriting.close()
        // A keyring that asks the person (KWallet's "create a wallet") and is cancelled can leave `secret-tool` waiting for good, and
        // the app waits for it before its window. After a while the tool is stopped and the keyring counts as refusing.
        if ended.wait(timeout: .now() + Self.patience) == .timedOut {
            process.terminate()
            _ = ended.wait(timeout: .now() + 2)
            return (Self.gaveUp, "")
        }
        let data = output.fileHandleForReading.readDataToEndOfFile()
        return (process.terminationStatus, String(decoding: data, as: UTF8.self))
    }

    /// How long a person has to answer the keyring's own question.
    private static let patience: DispatchTimeInterval = .seconds(20)
    /// The status of a `secret-tool` that was stopped for taking too long.
    static let gaveUp: Int32 = -1

    /// Where a program of this name is, as the shell would find it.
    private static func find(_ name: String) -> String? {
        (ProcessInfo.processInfo.environment["PATH"] ?? "").split(separator: ":").map { "\($0)/\(name)" }
            .first { FileManager.default.isExecutableFile(atPath: $0) }
    }
}
