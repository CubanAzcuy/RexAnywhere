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

    @Received private let copier: Copier
    @Received private let sender: TerminalSender

    public init(key: Pane, rex: any RexRepository, toaster: Toaster, copier: Copier, sender: TerminalSender) {
        self.copier = copier
        self.sender = sender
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
        let modes = rememberRetained { mutableStateOf(TerminalModes()) }
        let scrolledBack = rememberRetained { mutableStateOf(0) }
        let terminal = rex.snapshot.terminal(key.terminalId), link = rex.link
        let outbox = sender.waiting(for: key.terminalId), upload = sender.upload(to: key.terminalId)

        // Reads while there is something to read from. A lost link stops it, a new one starts it again.
        if let terminal, case .connected = link {
            StartedEffect(terminal.id) {
                while !Task.isCancelled {
                    if let read = try? await rex.screen(of: terminal), !Task.isCancelled {
                        if read != shown.value { shown.value = read }
                        sender.saw(read, of: terminal.id)
                    }
                    if let read = try? await rex.modes(of: terminal), !Task.isCancelled, read != modes.value {
                        modes.value = read
                        if !read.isAlternateScreen { scrolledBack.value = 0 }        // what was scrolled has ended
                    }
                    try? await Task.sleep(nanoseconds: 700_000_000)
                }
            }
        }

        if let terminal {
            StartedEffect(terminal.id) { await copyWhatProgramsCopy(in: terminal, from: rex, to: copier) }
        }

        // Sending goes on without this page; only what reads the screen after it, and the scrolls that wait, are the page's.
        if let terminal {
            LifecycleStartEffect(terminal.id) {
                let leave = sender.show(terminal.id) { if let read = try? await rex.screen(of: terminal) {
                    shown.value = read
                    sender.saw(read, of: terminal.id)
                } }
                return { scrolledBack.value = max(0, scrolledBack.value + leave()) }
            }
        }

        let eventSink = rememberEventSink { (event: PaneEvent) in
            switch event {
            case .draftChanged(let new): draft.value = new
            case .sendClicked:
                if !draft.value.isEmpty { markAnswered(shown.value, of: terminal) }
                addReply(draft.value, to: terminal, draft, scrolledBack)
            case .quickReplyClicked(let reply):
                markAnswered(shown.value, of: terminal)
                addReply(reply, to: terminal, draft, scrolledBack)
                tray.value = PaneTray.none
            case .typed(let text):
                if text.contains(where: { $0.isNewline || ("1"..."9").contains($0) }) { markAnswered(shown.value, of: terminal) }
                add(.typed(text), to: terminal, scrolledBack)
            case .pasted(let text): add(.pasted(text), to: terminal, scrolledBack)
            case .wrapToggled: wraps.value.toggle()
            case .trayClicked(let clicked): tray.value = tray.value == clicked ? PaneTray.none : clicked
            case .keyClicked(let key):
                if [TerminalKey(.enter), TerminalKey(.escape), TerminalKey("c")].contains(key) { markAnswered(shown.value, of: terminal) }
                if modes.value.scrollsItsHistory, key == TerminalKey(.pageUp) { addScroll(-notchesPerPage, to: terminal, scrolledBack) }
                else if modes.value.scrollsItsHistory, key == TerminalKey(.pageDown) { addScroll(notchesPerPage, to: terminal, scrolledBack) }
                else { add(.key(key), to: terminal, scrolledBack) }
            case .scrolled(let lines):
                if modes.value.scrollsItsHistory { addScroll(lines, to: terminal, scrolledBack) }
            case .olderClicked:
                if modes.value.scrollsItsHistory { addScroll(-notchesPerPage, to: terminal, scrolledBack) }
            case .newerClicked:
                if modes.value.scrollsItsHistory, scrolledBack.value > 0 { addScroll(notchesPerPage, to: terminal, scrolledBack) }
            case .latestClicked:
                if modes.value.scrollsItsHistory, scrolledBack.value > 0 {
                    add(.latest(min(scrolledBack.value + notchesBeyondLatest, TerminalModes.mostNotches)), to: terminal, scrolledBack)
                    scrolledBack.value = 0
                }
            case .optionClicked(let option):
                markAnswered(shown.value, of: terminal)
                if option.keys.isEmpty { add(.key(TerminalKey(Character(String(option.number)), ctrl: false)), to: terminal, scrolledBack) }
                else if let letter = option.answerLetter { add(.letter(letter), to: terminal, scrolledBack) }
                else { add(.typed(option.keys), to: terminal, scrolledBack) }
            case .filesPicked(let files):
                if let terminal, !files.isEmpty {
                    scrolledBack.value = 0              // their paths are typed in, and a program jumps to its end on input
                    sender.upload(files, to: terminal)
                }
                else if !files.isEmpty { toaster.show("The files weren't sent: the terminal isn't there.") }
            case .pickFailed(let why): toaster.show(why)
            case .selectTextClicked: if terminal != nil { navigator.push(PaneText(terminalId: key.terminalId)) }
            case .copyScreenClicked:
                let text = shown.value.text
                if text.isEmpty { toaster.show("Nothing to copy yet.") } else { copier.copy(text) }
            case .closeClicked:
                if let terminal {
                    sender.forget(terminal.id)
                    close(terminal)
                }
                navigator.back()
            case .backClicked: navigator.back()
            }
        }
        let sessionLabel = rex.snapshot.sessions.first { $0.id == terminal?.sessionId }?.label ?? ""
        // A prompt is only looked for at the end, so the whole screen need not be joined each time.
        return Screen(PaneState(terminal: terminal, link: link, screen: shown.value, prompt: sender.unanswered(Prompt(in: shown.value.last(60).text), of: key.terminalId), draft: draft.value,
                                isSending: outbox.contains { !$0.what.isScroll }, wraps: wraps.value, tray: tray.value, sessionLabel: sessionLabel,
                                upload: upload, scrollsHistory: modes.value.scrollsItsHistory,
                                scrolling: outbox.reversed().compactMap(\.what.direction).first, scrolledBack: scrolledBack.value,
                                isJumpingToLatest: outbox.contains { $0.what.isJump }), eventSink)
    }

    /// Something that answers was sent to a terminal that shows a question.
    private func markAnswered(_ screen: TerminalScreen, of terminal: RexTerminal?) {
        guard let terminal, let prompt = Prompt(in: screen.last(60).text) else { return }
        sender.answered(prompt, on: screen, of: terminal.id)
    }

    /// Anything but scrolling is input, on which a program jumps to its end.
    private func add(_ what: Sending.What, to terminal: RexTerminal?, _ scrolledBack: MutableState<Int>) {
        guard let terminal else { return }
        if !what.isScroll { scrolledBack.value = 0 }
        sender.add(what, to: terminal)
    }

    /// The field is emptied once the reply has arrived, unless something else is in it by then.
    private func addReply(_ reply: String, to terminal: RexTerminal?, _ draft: MutableState<String>, _ scrolledBack: MutableState<Int>) {
        guard let terminal else { return }
        scrolledBack.value = 0
        sender.add(.reply(reply), to: terminal) { if draft.value == reply { draft.value = "" } }
    }

    private func addScroll(_ lines: Int, to terminal: RexTerminal?, _ scrolledBack: MutableState<Int>) {
        guard lines != 0, terminal != nil else { return }
        scrolledBack.value = max(0, scrolledBack.value - lines)
        add(.scrolled(lines), to: terminal, scrolledBack)
    }

    private func close(_ terminal: RexTerminal) {
        Task { @MainActor in
            do { try await rex.close(terminal) } catch { if let problem = problem(error) { toaster.show(problem) } }
        }
    }
}

/// One thing to send.
struct Sending: Hashable {
    enum What: Hashable {
        case reply(String), typed(String), pasted(String), key(TerminalKey), scrolled(Int)
        /// The letter that answers a yes-or-no question.
        case letter(String)
        /// The jump back to the newest text: a scroll that nothing is added to.
        case latest(Int)

        var isScroll: Bool {
            switch self {
            case .scrolled, .latest: true
            case .reply, .typed, .pasted, .key, .letter: false
            }
        }

        var isJump: Bool { if case .latest = self { true } else { false } }

        var direction: ScrollDirection? {
            switch self {
            case .scrolled(let lines), .latest(let lines): lines < 0 ? .older : .newer
            case .reply, .typed, .pasted, .key, .letter: nil
            }
        }
    }
    var what: What
    var number: Int

    init(_ what: What, number: Int) {
        self.what = what
        self.number = number
    }
}
