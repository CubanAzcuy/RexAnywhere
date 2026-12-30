import DataAlerts
import Foundation
import SafeDI
import SwiftMultiplatformPlatformBridge

/// Linux: the desktop's notifications, shown by `notify-send` (libnotify 0.8 or newer). It runs while its notification is up and prints the
/// notification's number, then `default` when it is clicked. The app goes on running with its window closed to the side, so no connection
/// has to be kept up.
@Instantiable(fulfillingAdditionalTypes: [AlertSystem.self])
public final class PlatformAlertSystem: AlertSystem, Instantiable {
    /// The notification of each terminal that has one up.
    private var shown: [String: Shown] = [:]
    private var opened: (@MainActor (String) -> Void)?

    public init() { PlatformBridge.shared.transport = LinuxBridge() }

    public func post(_ alert: TerminalAlert) {
        guard let program = LinuxBridge.find("notify-send") else { return }
        let id = alert.terminalId
        let text = alert.sessionLabel.isEmpty ? alert.text : "\(alert.text) · \(alert.sessionLabel)"
        let replaced = shown[id]?.number
        withdraw(terminalId: id, keeping: true)
        let process = Process(), output = Pipe(), notification = Shown(process)
        process.executableURL = URL(fileURLWithPath: program)
        process.arguments = ["--app-name=RexAnywhere", "--print-id", "--action=default=Open"] + (replaced.map { ["--replace-id=\($0)"] } ?? [])
            + ["--", alert.title, text]
        process.standardOutput = output
        do { try process.run() } catch { return print("RexAnywhere: notification failed: \(error)") }
        shown[id] = notification
        let reading = output.fileHandleForReading
        Thread.detachNewThread { [weak self] in
            var said = ""
            while true {
                let data = reading.availableData
                if data.isEmpty { break }
                said += String(decoding: data, as: UTF8.self)
                let lines = said.split(separator: "\n").map(String.init)
                let number = lines.first.flatMap { Int($0) }, isClicked = lines.contains("default")
                Task { @MainActor in
                    if let number { notification.number = number }
                    if isClicked { self?.opened?(id) }
                }
                if isClicked { break }
            }
            process.waitUntilExit()
        }
    }

    public func withdraw(terminalId: String) { withdraw(terminalId: terminalId, keeping: false) }

    public func withdrawAll() {
        for id in Array(shown.keys) { withdraw(terminalId: id, keeping: false) }
    }

    public func keepConnection(_ status: String?) {}

    public func listen(opened: @escaping @MainActor (String) -> Void, disconnected: @escaping @MainActor () -> Void) { self.opened = opened }

    /// Stops waiting for a click, and takes the notification off the screen unless a new one is about to take its place.
    private func withdraw(terminalId: String, keeping: Bool) {
        guard let notification = shown.removeValue(forKey: terminalId) else { return }
        if notification.process.isRunning { notification.process.terminate() }
        guard !keeping, let number = notification.number, let bus = LinuxBridge.find("gdbus") else { return }
        let close = Process()
        close.executableURL = URL(fileURLWithPath: bus)
        close.arguments = ["call", "--session", "--dest", "org.freedesktop.Notifications", "--object-path", "/org/freedesktop/Notifications",
                           "--method", "org.freedesktop.Notifications.CloseNotification", "\(number)"]
        close.standardOutput = FileHandle.nullDevice
        try? close.run()
    }

    private final class Shown {
        let process: Process
        var number: Int?

        init(_ process: Process) { self.process = process }
    }
}
