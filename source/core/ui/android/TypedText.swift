import SwiftMultiplatform
import SwiftMultiplatformRuntime

/// A field's text, changed here at once as it is typed, and by `value` when something else changes it (a chip, a sent reply).
/// A field fed straight from a presenter's state is given the old text once more before the new arrives, which puts the cursor
/// in front of the first letter typed.
@Composable
public func rememberTyped(_ value: String) -> MutableState<String> {
    let typed = remember { mutableStateOf(value) }
    LaunchedEffect(value) { _ in typed.value = value }
    return typed
}
