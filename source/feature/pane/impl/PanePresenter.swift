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

    public init(
        key: Pane,
        rex: any RexRepository,
        toaster: Toaster,
        copier: Copier,
        sender: TerminalSender
    ) {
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
        // The wheel notches the program was sent towards older text since it last showed its end.
        let scrolledBack = rememberRetained { mutableStateOf(0) }
        let scrollback = rememberRetained { mutableStateOf(Scrollback()) }
        let command = rememberRetained { mutableStateOf(TerminalCommand?.none) }
        let isRead = rememberRetained { mutableStateOf(false) }
        let isAskingToClose = rememberRetained { mutableStateOf(false) }
        let reading = Reading(shown, isRead, scrollback, scrolledBack, modes, command)
        // Only this terminal and its session's name are watched: another terminal's change does not run the page again.
        let id = key.terminalId
        let own = remember(id) { computedStateOf { rex.snapshot.terminal(id) } }
        let ownLabel = remember(id) {
            computedStateOf {
                let session = rex.snapshot.terminal(id)?.sessionId;
                return rex.snapshot.sessions.first { $0.id == session }?.label ?? ""
            }
        }
        let terminal = own.value, link = rex.link
        let outbox = sender.waiting(for: key.terminalId), upload = sender.upload(to: key.terminalId)

        // Reads while there is something to read from. A lost link stops it, a new one starts it again.
        if let terminal, case .connected = link {
            StartedEffect(terminal.id) {
                while !Task.isCancelled {
                    if let read = try? await rex.modes(of: terminal), !Task.isCancelled,
                        read != modes.value
                    {
                        let was = modes.value
                        modes.value = read
                        // Another kind of screen, another history.
                        if was.scrollsItsHistory != read.scrollsItsHistory
                            || was.isAlternateScreen != read.isAlternateScreen
                        {
                            scrolledBack.value = 0
                            scrollback.value = scrollback.value.startingOver()
                        }
                    }
                    let back = scrolledBack.value
                    // A screen read while the place changed belongs to neither place.
                    if let read = try? await rex.screen(of: terminal), !Task.isCancelled,
                        back == scrolledBack.value
                    {
                        took(read, of: terminal, behind: sender.waiting(for: terminal.id), reading)
                    }
                    try? await Task.sleep(nanoseconds: 700_000_000)
                }
            }
        }

        if let terminal {
            StartedEffect(terminal.id) {
                await copyWhatProgramsCopy(in: terminal, from: rex, to: copier)
            }
        }

        // A terminal that was here and is closed, from this app or another, has nothing more to show: leave its page.
        let wasHere = rememberRetained { mutableStateOf(false) }
        if terminal != nil { StartedEffect("here") { wasHere.value = true } }
        if terminal == nil, wasHere.value, case .connected = link {
            StartedEffect("closed") { navigator.back() }
        }

        // Sending goes on without this page; only what reads the screen after it, and the scrolls that wait, are the page's.
        if let terminal {
            LifecycleStartEffect(terminal.id) {
                // What was just sent is still first in the line while this reads.
                let leave = sender.show(terminal.id) {
                    if let read = try? await rex.screen(of: terminal) {
                        took(
                            read,
                            of: terminal,
                            behind: Array(
                                sender
                                    .waiting(for: terminal.id)
                                    .dropFirst()
                            ),
                            reading
                        )
                    }
                }
                return {
                    let dropped = leave()
                    if dropped != 0 {
                        scrolledBack.value = max(0, scrolledBack.value + dropped)
                        scrollback.value = scrollback.value.ending()
                    }
                    // With no page to read it, a program left scrolled back would stay there.
                    jumpToLatest(of: terminal, reading)
                }
            }
        }

        let eventSink = rememberEventSink { (event: PaneEvent) in
            switch event {
            case .draftChanged(let new): draft.value = new
            case .sendClicked:
                if !draft.value.isEmpty { markAnswered(shown.value, of: terminal) }
                addReply(draft.value, to: terminal, draft, reading)
            case .quickReplyClicked(let reply):
                markAnswered(shown.value, of: terminal)
                addReply(reply, to: terminal, draft, reading)
                tray.value = PaneTray.none
            case .typed(let text):
                if text.contains(where: { $0.isNewline || ("1"..."9").contains($0) }) {
                    markAnswered(shown.value, of: terminal)
                }
                add(.typed(text), to: terminal, reading)
            case .pasted(let text): add(.pasted(text), to: terminal, reading)
            case .wrapToggled: wraps.value.toggle()
            case .trayClicked(let clicked):
                tray.value = tray.value == clicked ? PaneTray.none : clicked
            case .keyClicked(let key):
                if [TerminalKey(.enter), TerminalKey(.escape), TerminalKey("c")].contains(key) {
                    markAnswered(shown.value, of: terminal)
                }
                if modes.value.scrollsItsHistory, key == TerminalKey(.pageUp) {
                    ask(.pageUp, command)
                } else if modes.value.scrollsItsHistory, key == TerminalKey(.pageDown) {
                    ask(.pageDown, command)
                } else {
                    add(.key(key), to: terminal, reading)
                }
            case .topReached:
                if let terminal { fetchEarlier(of: terminal, reading) }
            case .endReached: jumpToLatest(of: terminal, reading)
            case .followingChanged(let follows):
                let next = scrollback.value.readerAway(!follows)
                if next != scrollback.value { scrollback.value = next }
            case .olderClicked: ask(.pageUp, command)
            case .newerClicked: ask(.pageDown, command)
            case .latestClicked:
                ask(.end, command)
                // A program can be scrolled back from before this page or from elsewhere, where nothing was counted. Asked for, the wheel
                // is turned also then; not for one that hears arrow keys, whose cursor would move.
                if let terminal, scrolledBack.value == 0, modes.value.scrollsItsHistory,
                    modes.value.reportsMouse
                {
                    sender.add(.latest(notchesToAnyLatest), to: terminal)
                } else {
                    jumpToLatest(of: terminal, reading)
                }
            case .optionClicked(let option):
                markAnswered(shown.value, of: terminal)
                if option.keys.isEmpty {
                    add(
                        .key(TerminalKey(Character(String(option.number)), ctrl: false)),
                        to: terminal,
                        reading
                    )
                } else if let letter = option.answerLetter {
                    add(.letter(letter), to: terminal, reading)
                } else {
                    add(.typed(option.keys), to: terminal, reading)
                }
            case .filesPicked(let files):
                if let terminal, !files.isEmpty {
                    jumpToLatest(of: terminal, reading)  // their paths are typed in, at the program's end
                    ask(.end, command)
                    sender.upload(files, to: terminal)
                } else if !files.isEmpty {
                    toaster.show("The files weren't sent: the terminal isn't there.")
                }
            case .pickFailed(let why): toaster.show(why)
            case .selectTextClicked:
                if terminal != nil { navigator.push(PaneText(terminalId: key.terminalId)) }
            case .copyScreenClicked:
                let text = shown.value.text
                if text.isEmpty { toaster.show("Nothing to copy yet.") } else { copier.copy(text) }
            case .closeClicked:
                if terminal != nil { isAskingToClose.value = true }
            case .closeConfirmed:
                isAskingToClose.value = false
                if let terminal {
                    sender.forget(terminal.id)
                    close(terminal)
                    navigator.back()
                }
            case .closeDismissed: isAskingToClose.value = false
            case .backClicked: navigator.back()
            }
        }
        let sessionLabel = ownLabel.value
        let history = scrollback.value.history
        var state = PaneState()
        state.terminal = terminal
        state.closingTerminal = isAskingToClose.value ? terminal : nil
        state.link = link
        state.screen = shown.value
        state.isRead = isRead.value
        state.rows = history.rows
        state.header = TerminalScreen(lines: history.header, palette: history.palette)
        state.rowBase = history.base
        state.generation = history.generation
        state.hasEarlier = modes.value.scrollsItsHistory
            ? !scrollback.value.reachedStart && !history.isEmpty
            : history.start > 0 && !history.isFull
        state.isLoadingEarlier = scrollback.value.isLoading
        state.command = command.value
        // A prompt is only looked for at the end, so the whole screen need not be joined each time. Scrolled back, the end isn't on it.
        state.prompt = scrolledBack.value > 0
            ? nil : sender.unanswered(Prompt(in: shown.value.last(60).text), of: key.terminalId)
        state.draft = draft.value
        state.isSending = outbox.contains { !$0.what.isScroll }
        state.wraps = wraps.value
        state.tray = tray.value
        state.sessionLabel = sessionLabel
        state.upload = upload
        state.scrollsHistory = modes.value.scrollsItsHistory
        state.linesBack = history.linesBack
        state.isJumpingToLatest = outbox.contains { $0.what.isJump }
        return Screen(state, eventSink)
    }

    /// Something that answers was sent to a terminal that shows a question.
    private func markAnswered(_ screen: TerminalScreen, of terminal: RexTerminal?) {
        guard let terminal, let prompt = Prompt(in: screen.last(60).text) else { return }
        sender.answered(prompt, on: screen, of: terminal.id)
    }

    /// Anything but scrolling is input: the program is brought to its end first, and the list goes there.
    private func add(_ what: Sending.What, to terminal: RexTerminal?, _ reading: Reading) {
        guard let terminal else { return }
        jumpToLatest(of: terminal, reading)
        ask(.end, reading.command)
        sender.add(what, to: terminal)
    }

    /// The field is emptied once the reply has arrived, unless something else is in it by then.
    private func addReply(
        _ reply: String,
        to terminal: RexTerminal?,
        _ draft: MutableState<String>,
        _ reading: Reading
    ) {
        guard let terminal else { return }
        jumpToLatest(of: terminal, reading)
        ask(.end, reading.command)
        sender.add(.reply(reply), to: terminal) { if draft.value == reply { draft.value = "" } }
    }

    private func ask(_ kind: TerminalCommand.Kind, _ command: MutableState<TerminalCommand?>) {
        command.value = TerminalCommand(number: (command.value?.number ?? 0) + 1, kind: kind)
    }

    /// The program that was scrolled back is sent to its newest text.
    private func jumpToLatest(of terminal: RexTerminal?, _ reading: Reading) {
        guard let terminal, reading.modes.value.scrollsItsHistory, reading.scrolledBack.value > 0
        else { return }
        sender.add(
            .latest(
                min(reading.scrolledBack.value + notchesBeyondLatest, TerminalModes.mostNotches)
            ),
            to: terminal
        )
        reading.scrolledBack.value = 0
        reading.scrollback.value = reading.scrollback.value.ending()
    }

    /// The reader wants what is above the list: a program that keeps its history is scrolled, a shell's is read from the server.
    private func fetchEarlier(of terminal: RexTerminal, _ reading: Reading) {
        if reading.modes.value.scrollsItsHistory {
            // On its way to the newest text the list is short and its top shows: that is not a wish for older text, and a scroll
            // behind the jump would end it (`LatestChase`).
            guard
                !sender
                    .waiting(for: terminal.id)
                    .contains(where: \.what.isJump)
            else { return }
            let modes = reading.modes.value
            let next = reading.scrollback.value.asking(
                byArrows: !modes.reportsMouse && modes.alternateScroll
            )
            reading.scrollback.value = next
            scroll(next.notches, terminal, reading)
        } else {
            let now = reading.scrollback.value
            guard !now.isLoading, !now.history.isFull, now.history.start > 0 else { return }
            reading.scrollback.value.isLoading = true
            Task { @MainActor in
                do {
                    let chunk = try await rex.earlier(of: terminal, before: now.history.start)
                    reading.scrollback.value = reading.scrollback.value.prepending(chunk)
                } catch {
                    reading.scrollback.value.isLoading = false
                    if let problem = problem(error) { toaster.show(problem) }
                }
            }
        }
    }

    private func scroll(_ notches: Int, _ terminal: RexTerminal, _ reading: Reading) {
        guard notches > 0 else { return }
        reading.scrolledBack.value += notches
        sender.add(.scrolled(-notches), to: terminal)
    }

    /// A screen that was read. With scrolls still to go it is a place on the way, and says nothing yet.
    private func took(
        _ read: TerminalScreen,
        of terminal: RexTerminal,
        behind waiting: [Sending],
        _ reading: Reading
    ) {
        if !waiting.contains(where: \.what.isScroll) {
            if read != reading.shown.value { reading.shown.value = read }
            reading.isRead.value = true
            let isProgram = reading.modes.value.scrollsItsHistory, before = reading.scrollback.value
            let next = isProgram
                ? before.readingProgram(read, isAtEnd: reading.scrolledBack.value == 0)
                : before.readingShell(read)
            if next != before { reading.scrollback.value = next }
            if isProgram { scroll(next.notches, terminal, reading) }
        }
        if reading.scrolledBack.value == 0 { sender.saw(read, of: terminal.id) }
    }

    private func close(_ terminal: RexTerminal) {
        Task { @MainActor in
            do { try await rex.close(terminal) } catch {
                if let problem = problem(error) { toaster.show(problem) }
            }
        }
    }
}

/// What a read of the screen, and the reader's asking for more, change.
struct Reading {
    var shown: MutableState<TerminalScreen>
    var isRead: MutableState<Bool>
    var scrollback: MutableState<Scrollback>
    var scrolledBack: MutableState<Int>
    var modes: MutableState<TerminalModes>
    var command: MutableState<TerminalCommand?>

    init(
        _ shown: MutableState<TerminalScreen>,
        _ isRead: MutableState<Bool>,
        _ scrollback: MutableState<Scrollback>,
        _ scrolledBack: MutableState<Int>,
        _ modes: MutableState<TerminalModes>,
        _ command: MutableState<TerminalCommand?>
    ) {
        self.shown = shown
        self.isRead = isRead
        self.scrollback = scrollback
        self.scrolledBack = scrolledBack
        self.modes = modes
        self.command = command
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
        /// A scroll by so far and no further.
        var isStep: Bool { if case .scrolled = self { true } else { false } }

    }
    var what: What
    var number: Int

    init(_ what: What, number: Int) {
        self.what = what
        self.number = number
    }
}
