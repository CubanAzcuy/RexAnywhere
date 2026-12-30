import CoreHostApi
import Foundation

// This computer, as Windows has it. The same types are in the folders of the other systems; the build takes one folder.

public struct SystemDataFolders: DataFolders {
    private let environment: [String: String]
    private let home: String

    public init() { self.init(environment: ProcessInfo.processInfo.environment, home: NSHomeDirectory()) }

    public init(environment: [String: String], home: String) {
        self.environment = environment
        self.home = home
    }

    public func folder(appName: String) -> String { (environment["LOCALAPPDATA"] ?? home + "\\AppData\\Local") + "\\" + appName }

    /// A folder under the user's profile is the user's own already.
    public func makePrivateFolder(_ path: String) throws {
        try FileManager.default.createDirectory(atPath: path, withIntermediateDirectories: true)
    }

    public func resolved(_ path: String) -> String {
        URL(fileURLWithPath: path).standardizedFileURL.resolvingSymlinksInPath().path
    }
}
