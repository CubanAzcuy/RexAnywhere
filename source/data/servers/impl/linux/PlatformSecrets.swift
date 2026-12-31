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
        try process.run()
        try standardInput.fileHandleForWriting.write(contentsOf: Data(input.utf8))
        try standardInput.fileHandleForWriting.close()
        let data = output.fileHandleForReading.readDataToEndOfFile()
        process.waitUntilExit()
        return (process.terminationStatus, String(decoding: data, as: UTF8.self))
    }

    /// Where a program of this name is, as the shell would find it.
    private static func find(_ name: String) -> String? {
        (ProcessInfo.processInfo.environment["PATH"] ?? "").split(separator: ":").map { "\($0)/\(name)" }
            .first { FileManager.default.isExecutableFile(atPath: $0) }
    }
}
