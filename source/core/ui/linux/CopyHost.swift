import CorePresenter
import SwiftMultiplatform
import SwiftMultiplatformRuntime

/// Puts what `Copier` is given on the clipboard and says so.
@Composable
public func CopyHost(_ copier: Copier, _ toaster: Toaster) {
    let clipboard = LocalClipboardManager.current
    DisposableEffect(ObjectIdentifier(copier)) {
        copier.attach { text, message in
            clipboard.setText(text)
            toaster.show(message ?? "Copied")
        }
    }
}
