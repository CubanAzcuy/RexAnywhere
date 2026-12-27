import CorePresenter
import SwiftMultiplatform
import SwiftMultiplatformRuntime

/// From Android 13 on the system itself shows what was copied, so there no "Copied" is added.
@Composable
public func CopyHost(_ copier: Copier, _ toaster: Toaster) {
    let clipboard = LocalClipboardManager.current
    DisposableEffect(ObjectIdentifier(copier)) {
        copier.attach { text, message in
            clipboard.setText(text)
            if let message { toaster.show(message) }
            else if (JavaObject.field("android.os.Build$VERSION", "SDK_INT").int ?? 0) < 33 { toaster.show("Copied") }
        }
    }
}
