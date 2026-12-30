import CoreHostApi
import Foundation

// This computer, as Linux has it. The same types are in the folders of the other systems; the build takes one folder.

public struct SystemDataFolders: DataFolders {
    private let environment: [String: String]
    private let home: String

    public init() { self.init(environment: ProcessInfo.processInfo.environment, home: NSHomeDirectory()) }

    public init(environment: [String: String], home: String) {
        self.environment = environment
        self.home = home
    }

    public func folder(appName: String) -> String { (environment["XDG_DATA_HOME"].flatMap { $0.hasPrefix("/") ? $0 : nil } ?? home + "/.local/share") + "/" + appName }

    public func makePrivateFolder(_ path: String) throws {
        try FileManager.default.createDirectory(atPath: path, withIntermediateDirectories: true, attributes: [.posixPermissions: 0o700])
    }

    public func resolved(_ path: String) -> String {
        let whole = path == "~" || path.hasPrefix("~/") ? home + path.dropFirst() : path
        return URL(fileURLWithPath: whole).standardizedFileURL.resolvingSymlinksInPath().path
    }
}
