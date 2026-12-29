import CorePresenter
import CoreUI

/// The terminal's history as its view takes it.
func terminalHistory(_ state: PaneState) -> TerminalHistory {
    TerminalHistory(rows: state.rows, header: state.header, base: state.rowBase, generation: state.generation, isProgram: state.scrollsHistory,
                    hasEarlier: state.hasEarlier, isLoadingEarlier: state.isLoadingEarlier, command: state.command)
}
