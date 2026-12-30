import CoreHostApi
import Foundation

// This computer, as macOS has it. The same types are in the folders of the other systems; the build takes one folder.

public struct SystemDataFolders: DataFolders {
    private let environment: [String: String]
    private let home: String

    public init() { self.init(environment: ProcessInfo.processInfo.environment, home: NSHomeDirectory()) }

    public init(environment: [String: String], home: String) {
        self.environment = environment
        self.home = home
    }

    public func folder(appName: String) -> String { home + "/Library/Application Support/" + appName }

    public func makePrivateFolder(_ path: String) throws {
        try FileManager.default.createDirectory(atPath: path, withIntermediateDirectories: true, attributes: [.posixPermissions: 0o700])
    }

    public func resolved(_ path: String) -> String {
        let whole = path == "~" || path.hasPrefix("~/") ? home + path.dropFirst() : path
        return URL(fileURLWithPath: whole).standardizedFileURL.resolvingSymlinksInPath().path
    }
}
