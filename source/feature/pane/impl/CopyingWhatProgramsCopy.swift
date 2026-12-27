import CorePresenter
import DataRexApi

/// While it runs, what a program in `terminal` copies goes to this device's clipboard. For the terminal that is on screen.
@MainActor
func copyWhatProgramsCopy(in terminal: RexTerminal, from rex: any RexRepository, to copier: Copier) async {
    for await copy in rex.programCopies() where copy.terminalId == terminal.id {
        guard let text = try? await rex.text(of: copy, in: terminal), !Task.isCancelled, !text.isEmpty else { continue }
        copier.copy(text, saying: "Copied from the terminal")
    }
}
