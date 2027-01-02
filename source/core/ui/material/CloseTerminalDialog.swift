import DataRexApi
import SwiftMultiplatform
import SwiftMultiplatformMaterial3
import SwiftMultiplatformRuntime

/// Asks before a terminal and its program are ended.
@Composable
public func CloseTerminalDialog(_ terminal: RexTerminal, onClose: @escaping () -> Void, onCancel: @escaping () -> Void) {
    AlertDialog(onDismissRequest: { onCancel() },
                confirmButton: { TextButton(onClick: { onClose() }) { Text("Close", color: MaterialThemeValues.colorScheme.error) } },
                dismissButton: { TextButton(onClick: { onCancel() }) { Text("Cancel") } },
                title: { Text("Close terminal \(materialPlainSymbols(terminalTitle(terminal)))?") },
                text: { Text("Its program ends.") })
}
