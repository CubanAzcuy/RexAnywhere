import DataAlerts
import SafeDI
import SwiftMultiplatformPlatformBridge
import UserNotifications

/// Apple: local notifications while the app runs, which on an iPhone or iPad is not long after it leaves the screen. Without a push server
/// there is nothing that could wake it, so no connection is kept.
@Instantiable(fulfillingAdditionalTypes: [AlertSystem.self])
public final class PlatformAlertSystem: AlertSystem, Instantiable {
    /// Which terminal a notification's number stands for. Not kept: a tap that starts the app again only opens it.
    private var terminals: [Int: String] = [:]
    /// The calls are made one after the other, so that a notification is not taken away before it is there.
    private var last: Task<Void, Never>?

    public init() { PlatformBridge.start() }

    public func post(_ alert: TerminalAlert) {
        let id = number(alert.terminalId)
        terminals[id] = alert.terminalId
        let text = alert.sessionLabel.isEmpty ? alert.text : "\(alert.text) · \(alert.sessionLabel)"
        then { try await PlatformBridge.shared.postNotification(id: id, channel: "waiting", title: alert.title, text: text) }
    }

    public func withdraw(terminalId: String) {
        let id = number(terminalId)
        then { try await PlatformBridge.shared.cancelNotification(id: id) }
    }

    /// Every notification of this app is about a terminal, and `terminals` does not know those an earlier run left behind.
    public func withdrawAll() {
        then {
            UNUserNotificationCenter.current().removeAllPendingNotificationRequests()
            UNUserNotificationCenter.current().removeAllDeliveredNotifications()
        }
    }

    public func keepConnection(_ status: String?) {}

    public func listen(opened: @escaping @MainActor (String) -> Void, disconnected: @escaping @MainActor () -> Void) {
        let taps = PlatformBridge.shared.notificationTaps
        Task { @MainActor [weak self] in
            for await id in taps { if let terminal = self?.terminals[id] { opened(terminal) } }
        }
    }

    /// The same for the same terminal every time (FNV-1a).
    private func number(_ terminalId: String) -> Int {
        Int(terminalId.utf8.reduce(UInt32(2_166_136_261)) { ($0 ^ UInt32($1)) &* 16_777_619 } & 0x7FFF_FFFF)
    }

    private func then(_ work: @escaping @MainActor () async throws -> Void) {
        let before = last
        last = Task { @MainActor in
            await before?.value
            do { try await work() } catch { print("RexAnywhere: notification failed: \(error)") }
        }
    }
}
