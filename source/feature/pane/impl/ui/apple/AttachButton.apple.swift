import CorePresenter
import CoreUI
import DataRexApi
import Foundation
import SwiftMultiplatform
import SwiftMultiplatformPlatformBridge
import SwiftMultiplatformRuntime

/// The paperclip: several photos from the system's photo picker, or one file from its document picker.
@Composable
func AttachButton(_ isEnabled: Bool, size: CGFloat, _ send: EventSink<PaneEvent>) {
    let photos = rememberPlatformLauncher(ActivityResultContracts.PickMultipleVisualMedia(maxItems: 10),
                                          onError: { send(.pickFailed($0.message)) }) { sendPicked($0, to: send) }
    let files = rememberPlatformLauncher(ActivityResultContracts.OpenDocument(),
                                         onError: { send(.pickFailed($0.message)) }) { sendPicked($0.map { [$0] } ?? [], to: send) }
    Menu(items: [MenuItem("Photos", systemImage: "photo.on.rectangle") { if isEnabled { photos.launch(.imageOnly) } },
                 MenuItem("File", systemImage: "folder") { if isEnabled { files.launch(["*/*"]) } }]) {
        RoundFace("paperclip", label: "Attach", background: TerminalChrome.key, tint: isEnabled ? TerminalChrome.text : TerminalChrome.secondary,
                  size: size, pointSize: 17)
    }
}

/// The files on their way, just above the reply.
@Composable
func UploadLine(_ upload: UploadProgress) {
    Text(upload.label, modifier: Modifier.empty.fillMaxWidth().padding(horizontal: 14), size: 15, color: TerminalChrome.text, overflow: .ellipsis,
         softWrap: false, maxLines: 1)
}
