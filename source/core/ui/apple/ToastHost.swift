import CorePresenter
import SwiftMultiplatform
import SwiftMultiplatformCupertino
import SwiftMultiplatformRuntime

/// Apple has no toast, so this is one: a glass capsule at the bottom that leaves by itself, with the haptic Apple's own confirmations have.
@Composable
public func ToastHost(
    _ toaster: Toaster,
    modifier: Modifier = .empty
) {
    // The text stays while it goes away, so that it can still be read.
    let text = remember { mutableStateOf("") }, isShown = remember { mutableStateOf(false) },
        count = remember { mutableStateOf(0) }
    DisposableEffect(ObjectIdentifier(toaster)) {
        toaster.attach {
            text.value = $0
                .prefix(1)
                .uppercased() + $0.dropFirst()
            isShown.value = true
            count.value += 1
        }
    }
    if isShown.value {
        LaunchedEffect(count.value) { _ in
            try? await Task.sleep(for: .seconds(2))
            if !Task.isCancelled { isShown.value = false }
        }
    }
    Box(
        modifier
            .fillMaxSize()
            .safeDrawingPadding()
            .padding(bottom: 16),
        contentAlignment: .bottomCenter
    ) {
        AnimatedVisibility(
            isShown.value,
            modifier: Modifier.empty.sensoryFeedback(.success, trigger: count.value),
            enter: fadeIn(),
            exit: fadeOut()
        ) { _ in
            Box(
                Modifier.empty
                    .glassEffect(.regular, in: .capsule)
                    .padding(horizontal: 20, vertical: 12)
            ) {
                Text(text.value, style: LocalTypography.current.subheadline, fontWeight: .semiBold)
            }
        }
    }
}
