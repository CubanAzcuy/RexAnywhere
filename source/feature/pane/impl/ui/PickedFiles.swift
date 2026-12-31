import CorePresenter
import DataRexApi
import SwiftMultiplatformPlatformBridge
import SwiftMultiplatformRuntime

/// Makes a new, empty file, keeps its uri in `place` and opens the system's camera to write the picture there.
func takePhoto(with camera: ManagedActivityResultLauncher<ActivityResultContracts.TakePicture>, into place: MutableState<String>, _ send: EventSink<PaneEvent>) {
    Task { @MainActor in
        do {
            // A number in the name, so that one photo on the terminal's machine is told from the next.
            place.value = try await PlatformBridge.shared.createFile("photo-\(Int.random(in: 100_000...999_999)).jpg")
            camera.launch(place.value)
        } catch {
            print("RexAnywhere: making a place for a photo failed: \(error)")
            send(.pickFailed("Couldn't take a photo: \((error as? PlatformError)?.message ?? "\(error)")"))
        }
    }
}

/// Why the camera gave no picture, in words for a person. A cancelled shot is no failure and doesn't come here.
func cameraFailure(_ error: PlatformError) -> String {
    switch error.code {
    case "denied": "RexAnywhere may not use the camera. You can allow it in Settings."
    case "launch": "Couldn't open a camera app."
    default: error.message
    }
}

/// Reads what a picker gave and sends it on. `uris` is empty when the person chose nothing.
func sendPicked(_ uris: [String], to send: EventSink<PaneEvent>) {
    guard !uris.isEmpty else { return }
    Task { @MainActor in
        do {
            var files: [OutgoingFile] = [], total = 0
            for uri in uris {
                // The size first: what is too big isn't read at all.
                let about = try await PlatformBridge.shared.readDocument(uri, maxBytes: 0)
                total += Int(about.size)
                if let refusal = Uploads.refusal(name: about.name, size: Int(about.size)) ?? Uploads.refusal(together: total) { return send(.pickFailed(refusal)) }
                // One more than the most, so that a size the system didn't know is caught when the files are sent.
                let document = try await PlatformBridge.shared.readDocument(uri, maxBytes: Uploads.largestFile + 1)
                files.append(OutgoingFile(name: document.name, bytes: document.bytes))
            }
            send(.filesPicked(files))
        } catch {
            print("RexAnywhere: reading a picked file failed: \(error)")
            send(.pickFailed("Couldn't read the file: \((error as? PlatformError)?.message ?? "\(error)")"))
        }
    }
}
