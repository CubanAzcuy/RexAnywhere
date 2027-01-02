import CorePresenter
import CoreUI
import SwiftMultiplatform
import SwiftMultiplatformCupertino
import SwiftMultiplatformRuntime

/// For a program that scrolls its own history: a screenful up and down, and while it is back from the end, how far and the way there.
/// The two arrows stay where they are; the rest comes above them.
@Composable
func ScrollControl(_ state: PaneState, _ send: EventSink<PaneEvent>, _ modifier: Modifier = .empty)
{
    Column(
        modifier.padding(end: 8, bottom: 8),
        verticalArrangement: .spacedBy(8),
        horizontalAlignment: .end
    ) {
        if state.linesBack > 0 {
            Text(
                "\(state.linesBack) lines back",
                modifier: Modifier.empty
                    .background(TerminalChrome.key, shape: .continuous(8))
                    .padding(horizontal: 8, vertical: 4),
                size: 13,
                color: TerminalChrome.text
            )
        }
        ScrollButton(
            "chevron.down.2",
            "Latest",
            isEnabled: !state.isJumpingToLatest,
            isBusy: state.isJumpingToLatest
        ) { send(.latestClicked) }
        ScrollButton("arrow.up", "Earlier", isEnabled: true, isBusy: state.isLoadingEarlier) {
            send(.olderClicked)
        }
        ScrollButton("arrow.down", "Later", isEnabled: true, isBusy: false) { send(.newerClicked) }
    }
}

/// A spinner takes the arrow's place while its scroll is on the way. One circle for all three looks: a circle of its own for each
/// leaves the old one behind on the screen when an arrow is switched on.
@Composable
private func ScrollButton(
    _ systemName: String,
    _ label: String,
    isEnabled: Bool,
    isBusy: Bool,
    onClick: @escaping () -> Void
) {
    let ground = TerminalChrome.key.copy(alpha: isEnabled || isBusy ? 0.75 : 0.45)
    let tint = TerminalChrome.text.copy(alpha: isEnabled ? 1 : 0.35)
    Box(
        Modifier.empty
            .size(44)
            .clip(.circle)
            .background(ground)
            .clickable(enabled: isEnabled && !isBusy, role: .button, onClick),
        contentAlignment: .center
    ) {
        if isBusy {
            ProgressView()
        } else {
            Icon(
                systemName: systemName,
                contentDescription: label,
                pointSize: 18,
                weight: .semibold,
                tint: tint
            )
        }
    }
}
