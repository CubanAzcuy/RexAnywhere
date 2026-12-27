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
        let modes = rememberRetained { mutableStateOf(TerminalModes()) }
        /// What waits to be sent, the first of it on its way: one at a time, so that keys arrive in the order they were pressed. `serial`
        /// numbers them, so that the same key twice is two pieces of work.
        let outbox = remember { mutableStateOf([Sending]()) }
        let serial = remember { mutableStateOf(0) }
        /// Beside the outbox, so that typing goes on while files are on their way.
        let upload = rememberRetained { mutableStateOf(UploadProgress?.none) }
        let terminal = rex.snapshot.terminal(key.terminalId), link = rex.link

        // Reads while there is something to read from. A lost link stops it, a new one starts it again.
        if let terminal, case .connected = link {
            StartedEffect(terminal.id) {
                while !Task.isCancelled {
                    if let read = try? await rex.screen(of: terminal), !Task.isCancelled, read != shown.value { shown.value = read }
                    if let read = try? await rex.modes(of: terminal), !Task.isCancelled, read != modes.value { modes.value = read }
                    try? await Task.sleep(nanoseconds: 700_000_000)
                }
            }
        }

        if let terminal, let work = outbox.value.first {
            StartedEffect(work.number) {
                do {
                    switch work.what {
                    case .reply(let reply): try await rex.send(reply, to: terminal)
                    case .typed(let text): try await rex.type(text, in: terminal)
                    case .pasted(let text): try await rex.paste(text, to: terminal)
                    case .key(let key): try await rex.press(key, in: terminal)
                    case .scrolled(let lines):
                        try await rex.scroll(lines, in: terminal)
                        // The program takes a moment to draw again.
                        try await Task.sleep(nanoseconds: 80_000_000)
                    }
                    if case .reply(let reply) = work.what, draft.value == reply { draft.value = "" }
                } catch {
                    toaster.show(describe(error))
                    outbox.value = outbox.value.filter { $0.number == work.number }        // what was to follow it would make no sense
                }
                // After a scroll at once, also with more of it waiting: the finger is still on its way.
                if outbox.value.count <= 1 || work.what.isScroll, let read = try? await rex.screen(of: terminal) { shown.value = read }
                if outbox.value.first?.number == work.number { outbox.value.removeFirst() }
            }
        }

        let eventSink = rememberEventSink { (event: PaneEvent) in
            switch event {
            case .draftChanged(let new): draft.value = new
            case .sendClicked: addReply(draft.value, to: outbox, serial)
            case .quickReplyClicked(let reply):
                addReply(reply, to: outbox, serial)
                tray.value = PaneTray.none
            case .typed(let text): addTyped(text, to: outbox, serial)
            case .pasted(let text): add(.pasted(text), to: outbox, serial)
            case .wrapToggled: wraps.value.toggle()
            case .trayClicked(let clicked): tray.value = tray.value == clicked ? PaneTray.none : clicked
            case .keyClicked(let key):
                if modes.value.scrollsItsHistory, key == TerminalKey(.pageUp) { addScroll(-notchesPerPage, to: outbox, serial) }
                else if modes.value.scrollsItsHistory, key == TerminalKey(.pageDown) { addScroll(notchesPerPage, to: outbox, serial) }
                else { add(.key(key), to: outbox, serial) }
            case .scrolled(let lines):
                if modes.value.scrollsItsHistory { addScroll(lines, to: outbox, serial) }
            case .optionClicked(let option): add(.key(TerminalKey(Character(String(option.number)), ctrl: false)), to: outbox, serial)
            case .filesPicked(let files):
                if let terminal, upload.value == nil, !files.isEmpty { send(files, to: terminal, showing: upload) }
                else if !files.isEmpty { toaster.show(terminal == nil ? "The files weren't sent: the terminal isn't there." : "Wait until the files before are sent.") }
            case .pickFailed(let why): toaster.show(why)
            case .closeClicked:
                if let terminal { close(terminal) }
                navigator.back()
            case .backClicked: navigator.back()
            }
        }
        let sessionLabel = rex.snapshot.sessions.first { $0.id == terminal?.sessionId }?.label ?? ""
        // A prompt is only looked for at the end, so the whole screen need not be joined each time.
        return Screen(PaneState(terminal: terminal, link: link, screen: shown.value, prompt: Prompt(in: shown.value.last(60).text), draft: draft.value,
                                isSending: outbox.value.contains { !$0.what.isScroll }, wraps: wraps.value, tray: tray.value, sessionLabel: sessionLabel,
                                upload: upload.value, scrollsHistory: modes.value.scrollsItsHistory), eventSink)
    }

    private func add(_ what: Sending.What, to outbox: MutableState<[Sending]>, _ serial: MutableState<Int>) {
        serial.value += 1
        outbox.value.append(Sending(what, number: serial.value))
    }

    /// A reply already on its way isn't sent again.
    private func addReply(_ reply: String, to outbox: MutableState<[Sending]>, _ serial: MutableState<Int>) {
        guard !outbox.value.contains(where: { $0.what == .reply(reply) }) else { return }
        add(.reply(reply), to: outbox, serial)
    }

    /// Typing that waits behind something on its way goes out in one piece.
    private func addTyped(_ text: String, to outbox: MutableState<[Sending]>, _ serial: MutableState<Int>) {
        if outbox.value.count > 1, case .typed(let before) = outbox.value[outbox.value.count - 1].what {
            outbox.value[outbox.value.count - 1].what = .typed(before + text)
        } else {
            add(.typed(text), to: outbox, serial)
        }
    }

    /// Scrolling that waits behind something on its way goes out in one piece; back and forth cancel out.
    private func addScroll(_ lines: Int, to outbox: MutableState<[Sending]>, _ serial: MutableState<Int>) {
        guard lines != 0 else { return }
        if outbox.value.count > 1, case .scrolled(let before) = outbox.value[outbox.value.count - 1].what {
            if before + lines == 0 { outbox.value.removeLast() }
            else { outbox.value[outbox.value.count - 1].what = .scrolled(before + lines) }
        } else {
            add(.scrolled(lines), to: outbox, serial)
        }
    }

    /// Not tied to the screen being shown: it goes on behind another app or screen, and is never started twice.
    private func send(_ files: [OutgoingFile], to terminal: RexTerminal, showing upload: MutableState<UploadProgress?>) {
        upload.value = UploadProgress(name: files[0].name, sent: 0, total: files.reduce(0) { $0 + $1.bytes.count })
        Task { @MainActor in
            do {
                try await rex.upload(files, to: terminal) { upload.value = $0 }
            } catch {
                print("RexAnywhere: upload failed: \(error)")               // a toast is soon gone
                toaster.show(describe(error))
            }
            upload.value = nil
        }
    }

    private func close(_ terminal: RexTerminal) {
        Task { @MainActor in
            do { try await rex.close(terminal) } catch { toaster.show(describe(error)) }
        }
    }
}

/// One thing to send.
struct Sending: Hashable {
    enum What: Hashable {
        case reply(String), typed(String), pasted(String), key(TerminalKey), scrolled(Int)

        var isScroll: Bool { if case .scrolled = self { true } else { false } }
    }
    var what: What
    var number: Int

    init(_ what: What, number: Int) {
        self.what = what
        self.number = number
    }
}
