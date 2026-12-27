import Foundation
import SwiftMultiplatform
import SwiftMultiplatformRuntime

/// A scrolling page in the grouped look, under the system's bar: cards with headings, and buttons that stand by themselves. (A `List` puts
/// a card around every one of those.)
@Composable
public func GroupedPage(_ content: @escaping () -> Void) {
    let colors = LocalColorScheme.current
    Box(Modifier.empty.fillMaxSize()) {
        PageGround(colors.groupedBackground)
        Column(Modifier.empty.fillMaxSize().imePadding().verticalScroll(rememberScrollState()), horizontalAlignment: .center) {
            Column(Modifier.empty.widthIn(max: 700).fillMaxWidth().padding(horizontal: 16, vertical: 12), verticalArrangement: .spacedBy(20)) {
                content()
            }
        }
    }
}

/// A card with a heading above it and a note below; both are left out when empty.
@Composable
public func CardGroup(_ heading: String = "", footer: String = "", _ content: @escaping () -> Void) {
    let colors = LocalColorScheme.current
    Column(Modifier.empty.fillMaxWidth(), verticalArrangement: .spacedBy(8)) {
        if !heading.isEmpty {
            Text(heading, modifier: Modifier.empty.padding(horizontal: 16), size: 15, fontWeight: .semiBold, color: colors.secondaryLabel)
        }
        Card { content() }
        if !footer.isEmpty {
            Text(footer, modifier: Modifier.empty.padding(horizontal: 16), size: 13, color: colors.secondaryLabel)
        }
    }
}

/// A field on a card's row.
@Composable
public func CardField(_ placeholder: String, text: String, keyboardOptions: KeyboardOptions, onChange: @escaping (String) -> Void,
                      onGo: (() -> Void)? = nil) {
    Box(Modifier.empty.fillMaxWidth().heightIn(min: 52).padding(horizontal: 16, vertical: 14), contentAlignment: .centerStart) {
        TextField(placeholder, text: Binding(get: { text }, set: { onChange($0) }), style: .plain, modifier: Modifier.empty.fillMaxWidth(),
                  keyboardOptions: keyboardOptions, keyboardActions: KeyboardActions(onGo: { onGo?() }))
    }
}

/// The page's one big action.
@Composable
public func WideButton(_ title: String, isEnabled: Bool = true, isLoading: Bool = false, onClick: @escaping () -> Void) {
    Button(title, modifier: Modifier.empty.fillMaxWidth(), style: .borderedProminent, controlSize: .large, enabled: isEnabled, isLoading: isLoading,
           borderShape: .capsule, onClick: onClick)
}
