import CorePresenter
import CoreUI
import DataRexApi
import Foundation
import SwiftMultiplatform
import SwiftMultiplatformCupertino
import SwiftMultiplatformPlatformBridge
import SwiftMultiplatformRuntime

/// The paperclip: a photo taken now where there is a camera, several photos from the system's photo picker, or one file from its document picker.
@Composable
func AttachButton(
    _ isEnabled: Bool,
    size: CGFloat,
    _ send: EventSink<PaneEvent>,
    background: Color = TerminalChrome.key,
    pointSize: CGFloat = 17
) {
    let photos = rememberPlatformLauncher(
        ActivityResultContracts.PickMultipleVisualMedia(maxItems: 10),
        onError: { send(.pickFailed($0.message)) }
    ) { sendPicked($0, to: send) }
    let files = rememberPlatformLauncher(
        ActivityResultContracts.OpenDocument(),
        onError: { send(.pickFailed($0.message)) }
    ) { sendPicked($0.map { [$0] } ?? [], to: send) }
    // Where the camera writes. It is saved, so that the picture is still found when the system ended the app behind the camera.
    let place = rememberSaveable { mutableStateOf("") }
    let camera = rememberPlatformLauncher(
        ActivityResultContracts.TakePicture(),
        onError: { send(.pickFailed(cameraFailure($0))) }
    ) { if $0 { sendPicked([place.value], to: send) } }
    // A device without a camera, a simulator for one, is not offered to take a photo.
    let access = rememberPermissionState(.camera)
    var items = [
        MenuItem("Photos", systemImage: "photo.on.rectangle") {
            if isEnabled { photos.launch(.imageOnly) }
        },
        MenuItem("File", systemImage: "folder") { if isEnabled { files.launch(["*/*"]) } }
    ]
    if let status = access.status, status != .unavailable {
        items.insert(
            MenuItem("Take Photo", systemImage: "camera") {
                if isEnabled { takePhoto(with: camera, into: place, send) }
            },
            at: 0
        )
    }
    Menu(items: items) {
        RoundFace(
            "paperclip",
            label: "Attach",
            background: background,
            tint: isEnabled ? TerminalChrome.text : TerminalChrome.secondary,
            size: size,
            pointSize: pointSize
        )
    }
}

/// The files on their way, just above the reply.
@Composable
func UploadLine(_ upload: UploadProgress) {
    Text(
        upload.label,
        modifier: Modifier.empty
            .fillMaxWidth()
            .padding(horizontal: 14),
        size: 15,
        color: TerminalChrome.text,
        overflow: .ellipsis,
        softWrap: false,
        maxLines: 1
    )
}
