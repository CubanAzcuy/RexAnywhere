import CorePresenter
import SwiftMultiplatform
import SwiftMultiplatformRuntime

/// Android's own toast.
@Composable
public func ToastHost(_ toaster: Toaster) {
    let context = LocalContext.current
    DisposableEffect(ObjectIdentifier(toaster)) {
        toaster.attach { JavaObject.call("android.widget.Toast", "makeText", .object(context), .string($0), 0).object?.call("show") }
    }
}
