/// Counts how far a finger or a wheel pulls past the end of the text, in wheel notches for the program: one for each line of travel.
public struct Notches {
    public var lineHeight: Double
    private var pulled = 0.0

    public init(lineHeight: Double = 17) { self.lineHeight = lineHeight }

    /// `travel` is downwards when positive, which leads to older text. The notches it completes, negative towards older text.
    public mutating func pull(_ travel: Double) -> Int {
        guard lineHeight > 0 else { return 0 }
        // Turning back starts afresh.
        if travel * pulled < 0 { pulled = 0 }
        pulled += travel
        let lines = Int(pulled / lineHeight)
        pulled -= Double(lines) * lineHeight
        return -lines
    }
}
