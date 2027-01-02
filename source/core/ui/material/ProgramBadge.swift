import DataRexApi
import SwiftMultiplatform
import SwiftMultiplatformMaterial3
import SwiftMultiplatformRuntime

/// A program's sign in a rounded square of its colour, with a dot when its status wants a look.
@Composable
public func ProgramBadge(
    _ terminal: RexTerminal,
    modifier: Modifier = .empty,
    size: CGFloat = 36,
    behind: Color? = nil
) {
    let look = programLook(terminal)
    let dot = statusDot(terminal, error: MaterialThemeValues.colorScheme.error)
    let ring = behind ?? MaterialThemeValues.colorScheme.surfaceContainer
    let glyph = materialPlainSymbols(look.glyph)
    Box(modifier.size(size + 4)) {
        Box(
            Modifier.empty
                .size(size)
                .align(.center)
                .background(Color(look.background), shape: .rounded(size * 0.28))
                .border(1, Color(0xFFFFFFFF).copy(alpha: 0.14), shape: .rounded(size * 0.28)),
            contentAlignment: .center
        ) {
            Text(
                glyph,
                size: max(13, look.glyph.count > 1 ? size * 0.38 : size * 0.52),
                fontWeight: .bold,
                fontDesign: .monospaced,
                color: Color(look.foreground),
                maxLines: 1
            )
        }
        if let dot {
            Box(
                Modifier.empty
                    .align(.topEnd)
                    .size(size * 0.34)
                    .background(ring, shape: .circle),
                contentAlignment: .center
            ) {
                Box(
                    Modifier.empty
                        .size(size * 0.24)
                        .background(dot, shape: .circle)
                )
            }
        }
    }
}

/// Orange when it waits for a person, blue when it works, red after an error.
private func statusDot(_ terminal: RexTerminal, error: Color) -> Color? {
    switch terminal.status?.state {
    case .blocked: Color(0xFFF08C00)
    case .working: Color(0xFF3B82F6)
    case .error: error
    case .done, .idle, nil: nil
    }
}
