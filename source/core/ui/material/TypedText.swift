import SwiftMultiplatform
import SwiftMultiplatformRuntime

/// A field's text, held here: it changes at once as it is typed, and by the app's `value` only when something else changes that (a chip,
/// a sent reply). A field fed straight from a presenter's state gets old text back while typing, which puts letters out of order.
public final class TypedText {
    private let shown: MutableState<String>
    private var echoes = MaterialEchoes()
    var tell: (String) -> Void = { _ in }

    fileprivate init(_ value: String) { shown = mutableStateOf(value) }

    public var text: String { shown.value }

    public func type(_ text: String) {
        shown.value = text
        echoes.tell(text)
        tell(text)
    }

    fileprivate func take(_ value: String) {
        if echoes.isNews(value) { shown.value = value }
    }
}

@Composable
public func rememberTyped(_ value: String, onChange: @escaping (String) -> Void) -> TypedText {
    let typed = remember { TypedText(value) }
    typed.tell = onChange
    LaunchedEffect(value) { _ in typed.take(value) }
    return typed
}
