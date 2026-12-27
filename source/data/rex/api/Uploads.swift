/// A file of this device, to put on a terminal's machine.
public struct OutgoingFile: Hashable, Sendable {
    public var name: String
    public var bytes: [UInt8]

    public init(name: String, bytes: [UInt8]) {
        self.name = name
        self.bytes = bytes
    }
}

/// How far an upload is.
public struct UploadProgress: Hashable, Sendable {
    /// The file on its way.
    public var name: String
    /// Bytes of all the files together.
    public var sent: Int
    public var total: Int

    public init(name: String, sent: Int, total: Int) {
        self.name = name
        self.sent = sent
        self.total = total
    }

    public var fraction: Double { total > 0 ? min(Double(sent) / Double(total), 1) : 0 }
    public var label: String { "Sending \(name)…  \(Int(fraction * 100))%" }
}

/// What is too big to send. The files are held in memory.
public enum Uploads {
    public static let largestFile = 50 * 1024 * 1024
    public static let largestTogether = 100 * 1024 * 1024

    /// Why a file of this size isn't sent, or nil when it may be.
    public static func refusal(name: String, size: Int) -> String? {
        size > largestFile ? "\(name) is over 50 MB, which is the most this app sends." : nil
    }

    public static func refusal(together size: Int) -> String? {
        size > largestTogether ? "These files are over 100 MB together. Send fewer at a time." : nil
    }

    public static func refusal(_ files: [OutgoingFile]) -> String? {
        for file in files {
            if let refusal = refusal(name: file.name, size: file.bytes.count) { return refusal }
        }
        return refusal(together: files.reduce(0) { $0 + $1.bytes.count })
    }
}
