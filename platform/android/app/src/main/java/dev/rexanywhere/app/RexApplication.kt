package dev.rexanywhere.app

import android.app.Application
import android.content.Context
import android.net.Uri
import androidx.activity.result.contract.ActivityResultContracts
import dev.swiftmultiplatform.platform.AndroidActivityResultRouter
import dev.swiftmultiplatform.platform.AndroidCapabilityPlugin
import dev.swiftmultiplatform.platform.BridgeContract
import dev.swiftmultiplatform.platform.PlatformBridge

/** Adds the app's own launchers to the library's before the first activity is made. */
class RexApplication : Application() {
    override fun onCreate() {
        super.onCreate()
        PlatformBridge.add(DocumentsPlugin())
        PlatformBridge.add(AlertsPlugin())
        PlatformBridge.add(TlsPlugin())
        Alerts.watch(this)
    }
}

/** Picking several documents at once; Swift's half is `OpenMultipleDocuments`. The uris are read right away, so no grant is kept. */
class DocumentsPlugin : AndroidCapabilityPlugin {
    override fun registerLaunchers(router: AndroidActivityResultRouter) {
        router.contract("rexanywhere.document.openMultiple", BridgeContract<Array<String>, List<Uri>>(
            ActivityResultContracts.OpenMultipleDocuments(),
            { _: Context, input: Any? -> (input as List<*>).filterIsInstance<String>().toTypedArray() },
            { _: Context, uris: List<Uri> -> uris.map { it.toString() } },
        ))
    }
}
