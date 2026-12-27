import CorePresenter
import DataRexApi
import SwiftMultiplatformPlatformBridge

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
