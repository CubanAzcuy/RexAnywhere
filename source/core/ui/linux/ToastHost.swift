import CorePresenter
import SwiftMultiplatform
import SwiftMultiplatformMaterial3
import SwiftMultiplatformRuntime

/// Material's colours the other way round, as a snackbar's: a message at the bottom that leaves by itself.
@Composable
public func ToastHost(
    _ toaster: Toaster,
    modifier: Modifier = .empty
) {
    let colors = MaterialThemeValues.colorScheme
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
            .padding(bottom: 24),
        contentAlignment: .bottomCenter
    ) {
        AnimatedVisibility(
            isShown.value,
            enter: fadeIn() + slideInVertically { $0 },
            exit: fadeOut() + slideOutVertically { $0 }
        ) { _ in
            Box(
                Modifier.empty
                    .background(colors.onSurface, shape: .rounded(22))
                    .padding(horizontal: 24, vertical: 12)
            ) {
                Text(text.value, size: 14, fontWeight: .semibold, color: colors.surface)
            }
        }
    }
}
