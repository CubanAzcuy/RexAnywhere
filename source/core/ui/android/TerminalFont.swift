import SwiftMultiplatform

/// JetBrains Mono, from the app's assets (OFL): Android's own monospaced font has no lines or boxes, and what stands in for them is wider
/// than a letter, so rules wrap and boxes don't close.
public let terminalFont = FontFamily(Font("JetBrainsMono-Regular"), Font("JetBrainsMono-Bold", weight: .bold), Font("JetBrainsMono-Italic", style: .italic))
