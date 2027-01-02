import DataRexApi
import Foundation
import SwiftMultiplatform
import SwiftMultiplatformCupertino
import SwiftMultiplatformRuntime

/// A rounded square in the program's colour with its sign, and a dot when the program is blocked, working or failed.
/// `ring` is the colour behind the badge, which parts the dot from it.
@Composable
public func ProgramBadge(
    _ terminal: RexTerminal,
    modifier: Modifier = .empty,
    size: CGFloat = 30,
    ring: Color? = nil
) {
    let look = programLook(terminal)
    let colors = LocalColorScheme.current
    let showsDot = isMarked(terminal)
    let dot = statusColor(terminal), behind = ring ?? colors.secondaryGroupedBackground
    Box(modifier.size(size), contentAlignment: .center) {
        ProgramGlyph(look, size: size)
        if showsDot {
            Box(
                Modifier.empty
                    .align(.topEnd)
                    .offset(x: 3, y: -3)
                    .size(size * 0.36)
                    .background(behind, shape: .circle),
                contentAlignment: .center
            ) {
                Box(
                    Modifier.empty
                        .size(size * 0.36 - 3)
                        .background(dot, shape: .circle)
                )
            }
        }
    }
}

/// The badge without a status, also for a program that isn't running yet.
@Composable
public func ProgramGlyph(
    _ look: ProgramLook,
    modifier: Modifier = .empty,
    size: CGFloat = 30
) {
    let isPrompt = look.glyph == ">_"
    Box(
        modifier
            .size(size)
            .background(Color(look.background), shape: .continuous(size * 0.27)),
        contentAlignment: .center
    ) {
        Text(
            textPresentation(look.glyph),
            size: size * (isPrompt ? 0.4 : 0.56),
            fontWeight: .bold,
            fontDesign: isPrompt ? .monospaced : .default,
            color: Color(look.foreground),
            softWrap: false,
            maxLines: 1
        )
    }
}

private func isMarked(_ terminal: RexTerminal) -> Bool {
    switch terminal.status?.state {
    case .blocked, .working, .error: true
    default: false
    }
}
