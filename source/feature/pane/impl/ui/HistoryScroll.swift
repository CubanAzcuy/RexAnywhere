import CorePresenter

/// What the terminal's view calls when it is pulled past an end; nil while the history is the app's own.
func historyScroll(_ state: PaneState, _ send: EventSink<PaneEvent>) -> ((Int) -> Void)? {
    state.scrollsHistory ? { send(.scrolled($0)) } : nil
}
