import SwiftMultiplatformRuntime

/// Which of the two panels has the keys: the list on the left, or what is open beside it. In a narrow window only that one is shown.
/// The app has one; a list's panel hands the keys over and a detail's panel hands them back. Main thread only.
public final class PanelFocus {
    public enum Side: Sendable { case list, detail }

    private let state = mutableStateOf(Side.list)

    public init() {}

    /// Snapshot state.
    public var side: Side { state.value }
    public func toDetail() { if state.value != .detail { state.value = .detail } }
    public func toList() { if state.value != .list { state.value = .list } }
}

public let LocalPanelFocus = staticCompositionLocalOf { PanelFocus() }

/// The id of the Rex terminal this command runs in, when it runs in one: its own text is not shown inside itself, and nothing is
/// sent to it. Nil outside Rex.
public let LocalOwnTerminalId = staticCompositionLocalOf { nil as String? }

/// The terminal only reads: nothing is sent to the server. A panel says so instead of offering what would be refused.
public let LocalReadOnly = staticCompositionLocalOf { false }
