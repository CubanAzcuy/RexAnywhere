import Foundation
import SwiftMultiplatform
import SwiftMultiplatformCupertino
import SwiftMultiplatformRuntime

/// The sizes of the grouped pages: a finger's on iPhone and iPad, a pointer's on the Mac, whose own type is 13 pt.
public enum GroupedSize {
    #if targetEnvironment(macCatalyst)
        public static let heading: CGFloat = 13, note: CGFloat = 12, text: CGFloat = 13,
            row: CGFloat = 40, field: CGFloat = 36, corner: CGFloat = 10
        public static let rowIcon: CGFloat = 24, chip: CGFloat = 32, chipIcon: CGFloat = 20,
            gap: CGFloat = 16, width: CGFloat = 560
    #else
        public static let heading: CGFloat = 15, note: CGFloat = 13, text: CGFloat = 16,
            row: CGFloat = 56, field: CGFloat = 52, corner: CGFloat = 22
        public static let rowIcon: CGFloat = 32, chip: CGFloat = 44, chipIcon: CGFloat = 24,
            gap: CGFloat = 20, width: CGFloat = 700
    #endif
}

/// A scrolling page in the grouped look, under the system's bar: cards with headings, and buttons that stand by themselves. (A `List` puts
/// a card around every one of those.)
@Composable
public func GroupedPage(
    modifier: Modifier = .empty,
    _ content: @escaping () -> Void
) {
    let colors = LocalColorScheme.current
    let onWindow = isOnWindow(LocalAppColumn.current)
    Box(modifier.fillMaxSize()) {
        if !onWindow { PageGround(pageColor(colors)) }
        Column(
            Modifier.empty
                .fillMaxSize()
                .imePadding()
                .verticalScroll(rememberScrollState()),
            horizontalAlignment: .center
        ) {
            Column(
                Modifier.empty
                    .widthIn(max: GroupedSize.width)
                    .fillMaxWidth()
                    .padding(horizontal: 16, vertical: 12),
                verticalArrangement: .spacedBy(GroupedSize.gap)
            ) {
                content()
            }
        }
    }
}

/// In the Mac's dark panel a page has the panel's ground.
private func pageColor(_ colors: ColorScheme) -> Color {
    #if targetEnvironment(macCatalyst)
        colors.isDark ? MacPanel.ground : colors.groupedBackground
    #else
        colors.groupedBackground
    #endif
}

/// The Mac's list column lies straight on the see-through window, so a page there has no ground of its own.
public func isOnWindow(_ column: AppColumn) -> Bool {
    #if targetEnvironment(macCatalyst)
        column == .list
    #else
        false
    #endif
}

/// A card with a heading above it and a note below; both are left out when empty.
@Composable
public func CardGroup(
    modifier: Modifier = .empty,
    _ heading: String = "",
    footer: String = "",
    _ content: @escaping () -> Void
) {
    let colors = LocalColorScheme.current
    Column(modifier.fillMaxWidth(), verticalArrangement: .spacedBy(8)) {
        if !heading.isEmpty {
            Text(
                heading,
                modifier: Modifier.empty.padding(horizontal: 16),
                size: GroupedSize.heading,
                fontWeight: .semiBold,
                color: colors.secondaryLabel
            )
        }
        Card { content() }
        if !footer.isEmpty {
            Text(
                footer,
                modifier: Modifier.empty.padding(horizontal: 16),
                size: GroupedSize.note,
                color: colors.secondaryLabel
            )
        }
    }
}

/// A field on a card's row.
@Composable
public func CardField(
    _ placeholder: String,
    text: String,
    keyboardOptions: KeyboardOptions,
    onChange: @escaping (String) -> Void,
    modifier: Modifier = .empty,
    onGo: (() -> Void)? = nil
) {
    Box(
        modifier
            .fillMaxWidth()
            .heightIn(min: GroupedSize.field)
            .padding(horizontal: 16, vertical: (GroupedSize.field - 24) / 2),
        contentAlignment: .centerStart
    ) {
        TextField(
            placeholder,
            text: Binding(get: { text }, set: { onChange($0) }),
            style: .plain,
            modifier: Modifier.empty.fillMaxWidth(),
            keyboardOptions: keyboardOptions,
            keyboardActions: KeyboardActions(onGo: { onGo?() })
        )
    }
}

/// The page's one big action.
@Composable
public func WideButton(
    _ title: String,
    modifier: Modifier = .empty,
    isEnabled: Bool = true,
    isLoading: Bool = false,
    onClick: @escaping () -> Void
) {
    Button(
        title,
        modifier: modifier.fillMaxWidth(),
        style: .borderedProminent,
        controlSize: .large,
        enabled: isEnabled,
        isLoading: isLoading,
        borderShape: .capsule,
        onClick: onClick
    )
}
