import Foundation
import SwiftMultiplatformPlatformBridge
import SwiftMultiplatformRuntime

/// Linux's side of the platform bridge, in Swift: the screens ask for files as they do on Android, and here the desktop's own file dialog
/// answers, `zenity` (GNOME and most others) or `kdialog` (KDE).
final class LinuxBridge: PlatformBridgeTransport, @unchecked Sendable {
    private let lock = NSLock()
    private var contracts: [String: String] = [:]

    func registerLauncher(key: String, contractId: String) { lock.withLock { contracts[key] = contractId } }
    func unregisterLauncher(key: String) { lock.withLock { contracts[key] = nil } }

    func launchExternal(key: String, contractId: String, inputPayload: [UInt8]) {
        Task.detached {
            let answer: BinaryValue
            switch contractId {
            case "permissions.request": answer = Self.value(.string(Self.notificationStatus))
            case "rexanywhere.document.openMultiple": answer = Self.choose(picturesOnly: false)
            default:
                // The one other thing the screens start is the choice of photos.
                answer = contractId.hasPrefix("media.") ? Self.choose(picturesOnly: true) : Self.failure("unsupported", "Not available on Linux")
            }
            let payload = answer.encoded()
            await MainActor.run { PlatformBridge.shared.launchers.deliver(key: key, payload: payload) }
        }
    }

    func invokeCapability(requestId: Int64, capabilityId: String, payload: [UInt8]) {
        Task.detached {
            let input = BinaryValue.decode(payload) ?? .null
            let answer: BinaryValue
            switch capabilityId {
            case "permissions.status": answer = Self.value(.string(Self.notificationStatus))
            case "content.read": answer = Self.read(input)
            default: answer = Self.failure("unsupported", "Not available on Linux")
            }
            let bytes = answer.encoded()
            await MainActor.run { PlatformBridge.shared.capabilities.deliver(requestId: requestId, payload: bytes) }
        }
    }

    func cancelCapability(requestId: Int64) {}
    func subscribeStream(subscriptionId: Int64, streamId: String, configPayload: [UInt8]) {}
    func unsubscribeStream(subscriptionId: Int64) {}

    /// There is no permission to ask for on a desktop, only whether there is a program that shows notifications.
    private static var notificationStatus: String { find("notify-send") == nil ? "unavailable" : "granted" }

    private static func value(_ value: BinaryValue) -> BinaryValue { .map(["value": value]) }
    private static func failure(_ code: String, _ message: String) -> BinaryValue { .map(["errorCode": .string(code), "errorMessage": .string(message)]) }

    /// The paths chosen in the desktop's dialog; none when it was closed.
    private static func choose(picturesOnly: Bool) -> BinaryValue {
        let pictures = "*.png *.jpg *.jpeg *.gif *.webp *.heic *.bmp"
        let command: (String, [String])
        if let zenity = find("zenity") {
            command = (zenity, ["--file-selection", "--multiple", "--separator=\n"] + (picturesOnly ? ["--file-filter=Pictures | \(pictures)"] : []))
        } else if let kdialog = find("kdialog") {
            command = (kdialog, ["--getopenfilename", "--multiple", "--separate-output", "."] + (picturesOnly ? ["Pictures (\(pictures))"] : []))
        } else {
            return failure("unsupported", "Install zenity or kdialog to choose files")
        }
        let process = Process(), output = Pipe()
        process.executableURL = URL(fileURLWithPath: command.0)
        process.arguments = command.1
        process.standardOutput = output
        do { try process.run() } catch { return failure("failed", "The file dialog could not be opened: \(error)") }
        let data = output.fileHandleForReading.readDataToEndOfFile()
        process.waitUntilExit()
        let paths = String(decoding: data, as: UTF8.self).split(separator: "\n").map { BinaryValue.string(String($0)) }
        return value(.list(process.terminationStatus == 0 ? paths : []))
    }

    /// As Android's: the file's name and size, and its bytes up to `maxBytes`.
    private static func read(_ input: BinaryValue) -> BinaryValue {
        guard case let .map(map) = input, case let .string(path)? = map["uri"], case let .int(most)? = map["maxBytes"] else {
            return failure("protocol", "Unreadable request")
        }
        do {
            let size = (try FileManager.default.attributesOfItem(atPath: path)[.size] as? NSNumber)?.int64Value ?? 0
            let file = try FileHandle(forReadingFrom: URL(fileURLWithPath: path))
            defer { try? file.close() }
            let bytes = most > 0 ? try file.read(upToCount: Int(most)) ?? Data() : Data()
            return value(.map(["name": .string((path as NSString).lastPathComponent), "mimeType": .string(""), "size": .int(size), "bytes": .bytes([UInt8](bytes))]))
        } catch {
            return failure("failed", error.localizedDescription)
        }
    }

    /// Where a program of this name is, as the shell would find it.
    static func find(_ name: String) -> String? {
        (ProcessInfo.processInfo.environment["PATH"] ?? "").split(separator: ":").map { "\($0)/\(name)" }
            .first { FileManager.default.isExecutableFile(atPath: $0) }
    }
}
