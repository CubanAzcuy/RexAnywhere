import DataRexApi
import Foundation
import SwiftMultiplatform
import SwiftMultiplatformCupertino
import SwiftMultiplatformRuntime

/// A terminal's row: badge, name and place or task, what it is doing below, and a capsule when it needs a look.
@Composable
public func TerminalRowContent(
    _ terminal: RexTerminal,
    modifier: Modifier = .empty
) {
    let colors = LocalColorScheme.current
    let detail = terminalDetail(terminal), word = statusWord(terminal),
        task = terminalTask(terminal)
    let showsWord = terminal.status?.state == .blocked || terminal.status?.state == .error
    Row(
        modifier
            .fillMaxWidth()
            .heightIn(min: detail.isEmpty && task.isEmpty ? 48 : 60)
            .padding(start: 14, top: 8, end: 12, bottom: 8),
        horizontalArrangement: .spacedBy(12),
        verticalAlignment: .center
    ) {
        ProgramBadge(terminal)
        Column(Modifier.empty.weight(1), verticalArrangement: .spacedBy(2)) {
            TerminalTitleText(terminal, titleSize: 17, placeSize: 15)
            if !task.isEmpty { TerminalTaskText(terminal, size: 15) }
            if !detail.isEmpty {
                Text(
                    detail,
                    size: 14,
                    color: colors.secondaryLabel,
                    overflow: .ellipsis,
                    softWrap: false,
                    maxLines: 1
                )
            }
        }
        if showsWord {
            Text(
                word,
                modifier: Modifier.empty
                    .background(colors.tertiaryFill, shape: .capsule)
                    .padding(horizontal: 8, vertical: 3),
                size: 12,
                fontWeight: .semiBold,
                color: colors.secondaryLabel
            )
        }
        Icon(
            systemName: "chevron.right",
            contentDescription: nil,
            pointSize: 13,
            weight: .semibold,
            tint: colors.tertiaryLabel
        )
    }
}

/// The name, then where it runs in grey; the place is what gets cut. A row with a task has the place after the task instead.
@Composable
public func TerminalTitleText(
    _ terminal: RexTerminal,
    titleSize: CGFloat,
    placeSize: CGFloat,
    modifier: Modifier = .empty,
    weight: FontWeight = .semiBold
) {
    let colors = LocalColorScheme.current
    let title = textPresentation(terminalTitle(terminal)),
        place = terminalTask(terminal).isEmpty ? terminalPlace(terminal) : ""
    Text(
        titleAndPlace(title, place, placeColor: colors.secondaryLabel, placeSize: placeSize),
        modifier: modifier,
        size: titleSize,
        fontWeight: weight,
        color: colors.label,
        overflow: .ellipsis,
        softWrap: false,
        maxLines: 1
    )
}

/// The line below a name that was given: the task, then where it runs while there is room.
@Composable
public func TerminalTaskText(
    _ terminal: RexTerminal,
    size: CGFloat,
    modifier: Modifier = .empty
) {
    let colors = LocalColorScheme.current
    let line = [textPresentation(terminalTask(terminal)), terminalPlace(terminal)]
        .filter { !$0.isEmpty }
        .joined(separator: "  ·  ")
    Text(
        line,
        modifier: modifier,
        size: size,
        color: colors.secondaryLabel,
        overflow: .ellipsis,
        softWrap: false,
        maxLines: 1
    )
}

private func titleAndPlace(_ title: String, _ place: String, placeColor: Color, placeSize: CGFloat)
    -> AnnotatedString
{
    let text = AnnotatedString.Builder(title)
    if !place.isEmpty, place != title {
        text.withStyle(SpanStyle(color: placeColor, fontSize: .sp(placeSize), fontWeight: .normal))
        { $0.append("  " + place) }
    }
    return text.toAnnotatedString()
}

/// One rounded card with a session's terminals, hairlines between them.
@Composable
public func SessionCard(
    _ terminals: [RexTerminal],
    modifier: Modifier = .empty,
    onClick: @escaping (RexTerminal) -> Void,
    onClose: @escaping (RexTerminal) -> Void
) {
    Card(modifier) {
        for (index, terminal) in terminals.enumerated() {
            key(terminal.id) {
                if index > 0 { Hairline(inset: 56) }
                ContextMenu(items: [
                    MenuItem("Close Terminal", systemImage: "trash", role: .destructive) {
                        onClose(terminal)
                    }
                ]) {
                    Box(
                        Modifier.empty
                            .fillMaxWidth()
                            .clickable(role: .button) { onClick(terminal) }
                    ) {
                        TerminalRowContent(terminal)
                    }
                }
            }
        }
    }
}

/// The grouped look's white (or dark grey) card.
@Composable
public func Card(_ modifier: Modifier = .empty, _ content: @escaping () -> Void) {
    let colors = LocalColorScheme.current
    let shape = Shape.continuous(GroupedSize.corner)
    Column(
        modifier
            .fillMaxWidth()
            .clip(shape)
            .background(colors.secondaryGroupedBackground, shape: shape)
    ) { content() }
}

@Composable
public func Hairline(
    modifier: Modifier = .empty,
    inset: CGFloat = 16
) {
    let colors = LocalColorScheme.current
    Box(
        modifier
            .fillMaxWidth()
            .padding(start: inset)
            .height(0.5)
            .background(colors.separator)
    )
}
