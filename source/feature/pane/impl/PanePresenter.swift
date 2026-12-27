import CoreNavigation
import CorePresenter
import CorePrompts
import DataRexApi
import FeaturePaneApi
import SafeDI
import SwiftMultiplatformRuntime

/// Shows one terminal and answers it. While the screen is shown it reads the terminal's screen again and again; what is typed is kept
/// with the screen until it is sent.
@Instantiable
public struct PanePresenter: Presenter, Instantiable {
    @Forwarded private let key: Pane
    @Received private let rex: any RexRepository
    @Received private let toaster: Toaster

    public init(key: Pane, rex: any RexRepository, toaster: Toaster) {
        self.key = key
        self.rex = rex
        self.toaster = toaster
    }

    @Composable
    public func present(navigator: any Navigator) -> Screen<PaneState, PaneEvent> {
        let draft = rememberRetainedSaveable { "" }
        let wraps = rememberRetainedSaveable { true }
        let tray = rememberRetainedSaveable { PaneTray.none }
        let shown = rememberRetained { mutableStateOf(TerminalScreen.empty) }
        /// What is being sent: work that follows this value, so the same text is never sent twice.
        let sending = remember { mutableStateOf(Sending?.none) }
        let terminal = rex.snapshot.terminal(key.terminalId), link = rex.link

        // Reads while there is something to read from. A lost link stops it, a new one starts it again.
        if let terminal, case .connected = link {
            StartedEffect(terminal.id) {
                while !Task.isCancelled {
                    if let read = try? await rex.screen(of: terminal), !Task.isCancelled, read != shown.value { shown.value = read }
                    try? await Task.sleep(nanoseconds: 700_000_000)
                }
            }
        }

        if let terminal, let work = sending.value {
            StartedEffect(work) {
                do {
                    switch work.what {
                    case .text(let reply): try await rex.send(reply, to: terminal)
                    case .key(let key): try await rex.press(key, in: terminal)
                    }
                    if case .text(let reply) = work.what, draft.value == reply { draft.value = "" }
                } catch { toaster.show(describe(error)) }
                if let read = try? await rex.screen(of: terminal) { shown.value = read }
                if sending.value == work { sending.value = nil }
            }
        }

        let eventSink = rememberEventSink { (event: PaneEvent) in
            switch event {
            case .draftChanged(let new): draft.value = new
            case .sendClicked: sending.value = Sending(.text(draft.value), after: sending.value)
            case .quickReplyClicked(let reply):
                sending.value = Sending(.text(reply), after: sending.value)
                tray.value = PaneTray.none
            case .wrapToggled: wraps.value.toggle()
            case .trayClicked(let clicked): tray.value = tray.value == clicked ? PaneTray.none : clicked
            case .keyClicked(let key): sending.value = Sending(.key(key), after: sending.value)
            case .optionClicked(let option):
                sending.value = Sending(.key(TerminalKey(Character(String(option.number)), ctrl: false)), after: sending.value)
            case .closeClicked:
                if let terminal { close(terminal) }
                navigator.back()
            case .backClicked: navigator.back()
            }
        }
        let sessionLabel = rex.snapshot.sessions.first { $0.id == terminal?.sessionId }?.label ?? ""
        // A prompt is only looked for at the end, so the whole screen need not be joined each time.
        return Screen(PaneState(terminal: terminal, link: link, screen: shown.value, prompt: Prompt(in: shown.value.last(60).text), draft: draft.value,
                                isSending: sending.value != nil, wraps: wraps.value, tray: tray.value, sessionLabel: sessionLabel), eventSink)
    }

    private func close(_ terminal: RexTerminal) {
        Task { @MainActor in
            do { try await rex.close(terminal) } catch { toaster.show(describe(error)) }
        }
    }
}

/// One thing to send. `number` makes the same key pressed twice two different pieces of work.
struct Sending: Hashable {
    enum What: Hashable { case text(String), key(TerminalKey) }
    var what: What
    var number: Int

    init(_ what: What, after last: Sending?) {
        self.what = what
        number = (last?.number ?? 0) + 1
    }
}
