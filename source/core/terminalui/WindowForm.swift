/// The terminal's forms: a window too narrow for two panels side by side, and one wide enough.
public enum WindowForm: Sendable {
    case narrow, wide

    /// Narrower than this many columns is narrow.
    public static let wideFrom = 80

    public init(columns: Int) {
        self = columns >= Self.wideFrom ? .wide : .narrow
    }
}
