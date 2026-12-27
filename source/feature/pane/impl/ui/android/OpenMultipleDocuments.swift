import SwiftMultiplatformPlatformBridge
import SwiftMultiplatformRuntime

/// Android's `ActivityResultContracts.OpenMultipleDocuments`, which the library doesn't have; platform/android has its Kotlin half.
/// The input is the MIME types that can be chosen, the result the content uris.
struct OpenMultipleDocuments: ActivityResultContract {
    var contractId: String { "rexanywhere.document.openMultiple" }
    func createInput(_ input: [String]) -> BinaryValue { .list(input.map { .string($0) }) }
    func parseResult(_ value: BinaryValue) -> [String] {
        guard case let .list(list) = value else { return [] }
        return list.compactMap { if case let .string(uri) = $0 { uri } else { nil } }
    }
}
