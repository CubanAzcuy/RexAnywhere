import DataRexApi
import SwiftMultiplatform
import SwiftMultiplatformCupertino
import SwiftMultiplatformRuntime

/// Asks before a terminal and its program are ended. The last terminal asked about is kept, so that the words stay while the alert fades.
@Composable
public func CloseTerminalQuestion(_ closing: RexTerminal?, onClose: @escaping () -> Void, onCancel: @escaping () -> Void) {
    let asked = remember { mutableStateOf(RexTerminal?.none) }
    if let closing, asked.value != closing { asked.value = closing }
    let name = (closing ?? asked.value).map { textPresentation(terminalTitle($0)) } ?? ""
    // The buttons say what happens: closing the alert by itself must not say "no" before "Close" has said yes.
    Alert("Close terminal \(name)?", isPresented: Binding(get: { closing != nil }, set: { _ in }), message: "Its program ends.",
          actions: [AlertAction("Close", role: .destructive) { onClose() }, .cancel { onCancel() }])
}
