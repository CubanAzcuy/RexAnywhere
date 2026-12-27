import Foundation

/// The colours a piece of terminal text is drawn with, all 0xRRGGBB.
public struct TerminalInk: Hashable, Sendable {
    public var foreground: UInt32
    /// Nil for the screen's own.
    public var background: UInt32?
    /// Under 1 for dim text.
    public var opacity: Double

    public init(foreground: UInt32, background: UInt32? = nil, opacity: Double = 1) {
        self.foreground = foreground
        self.background = background
        self.opacity = opacity
    }
}

/// The terminal is dark whatever the system looks like. Where the server has no theme for it, these are Rex's own colours.
public let terminalScreenBackground: UInt32 = 0x0E141B
public let terminalScreenForeground: UInt32 = 0xC9D4DE

/// From what a program asked for to what can be read: inverse swaps the two, and a colour too close to what is behind it (palette black or
/// blue on the dark screen) is moved away from it. Dim text is drawn at 60 %, so its colour starts brighter.
/// `screenText` and `screenGround` are the theme's, where the server told them. A theme's colours are chosen for its ground, so with
/// `keeping` under the usual ratio they are left as they are unless they can hardly be seen at all.
public func terminalInk(foreground: UInt32?, background: UInt32?, isDim: Bool, isInverse: Bool, screenText: UInt32 = terminalScreenForeground,
                        screenGround: UInt32 = terminalScreenBackground, keeping: Double? = nil) -> TerminalInk {
    var text = foreground ?? screenText, behind = background
    if isInverse {
        behind = text
        text = background ?? screenGround
    }
    let ratio = keeping ?? (isDim ? 9.0 : 4.5)
    return TerminalInk(foreground: readableColor(text, on: behind ?? screenGround, ratio: ratio), background: behind, opacity: isDim ? 0.6 : 1)
}

/// WCAG's contrast of two colours, 1 to 21.
public func contrastRatio(_ a: UInt32, _ b: UInt32) -> Double {
    let first = luminance(a), second = luminance(b)
    return (max(first, second) + 0.05) / (min(first, second) + 0.05)
}

/// `color` if it already stands out from `behind` by `ratio`, else mixed with white (or with black on a light ground) until it does.
public func readableColor(_ color: UInt32, on behind: UInt32, ratio: Double) -> UInt32 {
    let toward: UInt32 = contrastRatio(0xFFFFFF, behind) >= contrastRatio(0x000000, behind) ? 0xFFFFFF : 0x000000
    var result = color, amount = 0.0
    while amount < 1, contrastRatio(result, behind) < ratio {
        amount += 0.05
        result = mixedColor(color, toward, min(amount, 1))
    }
    return result
}

private func mixedColor(_ from: UInt32, _ to: UInt32, _ amount: Double) -> UInt32 {
    [16, 8, 0].reduce(0) { result, shift in
        let start = Double(from >> shift & 0xFF), end = Double(to >> shift & 0xFF)
        return result | UInt32((start + (end - start) * amount).rounded()) << shift
    }
}

private func luminance(_ color: UInt32) -> Double {
    zip([16, 8, 0], [0.2126, 0.7152, 0.0722]).reduce(0) { sum, part in
        let value = Double(color >> part.0 & 0xFF) / 255
        return sum + part.1 * (value <= 0.04045 ? value / 12.92 : pow((value + 0.055) / 1.055, 2.4))
    }
}

/// Signs such as "✳" and "⏺" have an emoji form that a phone prefers. A terminal means the plain sign, so ask for it.
public func textPresentation(_ text: String) -> String {
    guard text.unicodeScalars.contains(where: { $0.value >= 0x2000 }) else { return text }
    var result = String.UnicodeScalarView()
    let scalars = Array(text.unicodeScalars)
    for (index, scalar) in scalars.enumerated() {
        result.append(scalar)
        guard scalar.value >= 0x2000, scalar.value < 0x1F000, scalar.properties.isEmoji, !scalar.properties.isEmojiPresentation else { continue }
        let next = index + 1 < scalars.count ? scalars[index + 1].value : 0
        if next != 0xFE0E, next != 0xFE0F { result.append("\u{FE0E}") }
    }
    return String(result)
}

/// A line that is only a drawn rule. It is cut at the screen's edge rather than wrapped into several.
public func isRule(_ line: String) -> Bool {
    let drawn = line.unicodeScalars.filter { $0 != " " }
    return drawn.count >= 8 && drawn.allSatisfy { (0x2500...0x257F).contains($0.value) || $0 == "-" || $0 == "=" || $0 == "_" }
}
