import DataAlerts
import SafeDI
import SwiftMultiplatformPlatformBridge
import SwiftMultiplatformRuntime

/// Android: platform/android has the Kotlin half, with the notifications and the foreground service that keeps the app alive.
@Instantiable(fulfillingAdditionalTypes: [AlertSystem.self])
public final class PlatformAlertSystem: AlertSystem, Instantiable {
    /// The calls are made one after the other, so that a notification is not taken away before it is there.
    private var last: Task<Void, Never>?

    public init() {}

    public func post(_ alert: TerminalAlert) {
        call("post", .map(["id": .string(alert.terminalId), "title": .string(alert.title), "text": .string(alert.text), "sub": .string(alert.sessionLabel)]))
    }

    public func withdraw(terminalId: String) { call("cancel", .string(terminalId)) }
    public func withdrawAll() { call("cancelAll", .null) }
    public func keepConnection(_ status: String?) { call("connection", status.map { .string($0) } ?? .null) }

    public func listen(opened: @escaping @MainActor (String) -> Void, disconnected: @escaping @MainActor () -> Void) {
        let taps = PlatformBridge.shared.streams.stream("rexanywhere.alerts.open")
        let ends = PlatformBridge.shared.streams.stream("rexanywhere.alerts.disconnect")
        Task { @MainActor in
            for await event in taps { if case let .string(id) = event { opened(id) } }
        }
        Task { @MainActor in
            for await _ in ends { disconnected() }
        }
    }

    private func call(_ name: String, _ input: BinaryValue) {
        let before = last
        last = Task { @MainActor in
            await before?.value
            do { _ = try await PlatformBridge.shared.capabilities.invoke("rexanywhere.alerts." + name, input) }
            catch { print("RexAnywhere: alerts \(name) failed: \(error)") }
        }
    }
}
