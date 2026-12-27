import CorePresenter
import SwiftMultiplatform
import SwiftMultiplatformLinuxStyles
import SwiftMultiplatformRuntime

/// In the window's colours the other way round, so that it stands out in every look: a message at the bottom that leaves by itself.
@Composable
public func ToastHost(_ toaster: Toaster) {
    let look = LocalLinuxLook.current
    // The text stays while it goes away, so that it can still be read.
    let text = remember { mutableStateOf("") }, isShown = remember { mutableStateOf(false) }, count = remember { mutableStateOf(0) }
    DisposableEffect(ObjectIdentifier(toaster)) {
        toaster.attach {
            text.value = $0.prefix(1).uppercased() + $0.dropFirst()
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
    Box(Modifier.empty.fillMaxSize().padding(bottom: 24), contentAlignment: .bottomCenter) {
        AnimatedVisibility(isShown.value, enter: fadeIn() + slideInVertically { $0 }, exit: fadeOut() + slideOutVertically { $0 }) { _ in
            Box(Modifier.empty.background(look.text.copy(alpha: 1), shape: .rounded(min(look.buttonRadius, 22))).padding(horizontal: 24, vertical: 12)) {
                BasicText(text.value, style: look.text(1, .bold).copy(color: look.window))
            }
        }
    }
}
