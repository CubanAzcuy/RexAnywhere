import CorePresenter
import CorePrompts
import CoreRex
import DataRexApi
import Foundation
import SafeDI
import SwiftMultiplatformRuntime

/// What was sent to terminals and hasn't arrived: keys, text and files. It lives as long as the app, not as long as a page, so that what a
/// person has sent still arrives after they leave. Only scrolling belongs to the page and goes with it. Main thread only.
///
/// Each terminal has one thing on its way at a time, so that they arrive in the order they were pressed; files go beside that.
@Instantiable
public final class TerminalSender: Instantiable {
    @Received private let rex: any RexRepository
    @Received private let toaster: Toaster
    /// By terminal id; the first of each is on its way.
    private let queues = mutableStateOf([String: [Sending]]())
    private let uploads = mutableStateOf([String: UploadProgress]())
    /// The question each terminal was last answered, by terminal id, while the terminal still shows it.
    private let answeredPrompts = mutableStateOf([String: Answered]())
    /// Seconds that only go forward.
    var now: () -> TimeInterval = { ProcessInfo.processInfo.systemUptime }
    /// How long after the answer arrived a screen that has not changed at all is taken to say that it did not.
    static let answerHolds: TimeInterval = 4
    /// The time a program has to draw between two looks at it on the way to its newest text.
    static let chasePause: UInt64 = 250_000_000
    private var working: Set<String> = []
    private var serial = 0
    /// How the page that shows a terminal reads its screen; only while it is shown.
    private var pages: [String: (number: Int, read: @MainActor () async -> Void)] = [:]
    /// What to do when the piece with that number has arrived.
    private var arrivals: [Int: () -> Void] = [:]

    public init(rex: any RexRepository, toaster: Toaster) {
        self.rex = rex
        self.toaster = toaster
    }

    func waiting(for terminalId: String) -> [Sending] { queues.value[terminalId] ?? [] }
    func upload(to terminalId: String) -> UploadProgress? { uploads.value[terminalId] }

    /// What an answer was sent to: its card is put away.
    func answered(_ prompt: Prompt, on screen: TerminalScreen, of terminalId: String) {
        let before = answeredPrompts.value[terminalId]
        let hasReturned = before?.hasReturned == true && before?.prompt.isSameAsking(as: prompt) == true
        answeredPrompts.value[terminalId] = Answered(prompt: prompt, screen: screen.last(60).text, at: now(), hasReturned: hasReturned)
    }

    /// The question to show of the one the screen holds: none that is answered already.
    func unanswered(_ prompt: Prompt?, of terminalId: String) -> Prompt? {
        guard let prompt else { return nil }
        if let answered = answeredPrompts.value[terminalId], !answered.isBack, answered.prompt.isSameAsking(as: prompt) { return nil }
        return prompt
    }

    /// A screen was read, changed or not: once it no longer shows the answered question, the same words later are a new asking. A screen
    /// that still is exactly the one the answer was sent to, a while after it arrived, says that the answer was lost: the card comes back,
    /// but only once, and then not again before the question has left the screen.
    func saw(_ screen: TerminalScreen, of terminalId: String) {
        guard let answered = answeredPrompts.value[terminalId] else { return }
        let text = screen.last(60).text
        if Prompt(in: text)?.isSameAsking(as: answered.prompt) != true {
            answeredPrompts.value[terminalId] = nil
        } else if !answered.hasReturned, text == answered.screen, waiting(for: terminalId).isEmpty, now() - answered.at >= Self.answerHolds {
            answeredPrompts.value[terminalId]?.isBack = true
            answeredPrompts.value[terminalId]?.hasReturned = true
        }
    }

    /// The page of a terminal is shown: it reads the screen after what was sent. The answer is called when the page is left; it drops the
    /// scrolls that wait and says how many notches they were.
    func show(_ terminalId: String, read: @escaping @MainActor () async -> Void) -> () -> Int {
        serial += 1
        let number = serial
        pages[terminalId] = (number, read)
        return { [self] in
            guard pages[terminalId]?.number == number else { return 0 }
            pages[terminalId] = nil
            return dropWaitingScrolls(of: terminalId)
        }
    }

    /// A reply already on its way isn't sent again. Typing and scrolling that wait behind something go out in one piece; scrolling back and
    /// forth cancels out.
    func add(_ what: Sending.What, to terminal: RexTerminal, onArrival: (() -> Void)? = nil) {
        var queue = waiting(for: terminal.id)
        if case .reply = what, queue.contains(where: { $0.what == what }) { return }
        if queue.count > 1, case .typed(let new) = what, case .typed(let before) = queue[queue.count - 1].what {
            queue[queue.count - 1].what = .typed(before + new)
        } else if queue.count > 1, case .scrolled(let new) = what, case .scrolled(let before) = queue[queue.count - 1].what {
            if before + new == 0 { queue.removeLast() }
            else { queue[queue.count - 1].what = .scrolled(before + new) }
        } else {
            serial += 1
            queue.append(Sending(what, number: serial))
            arrivals[serial] = onArrival
        }
        queues.value[terminal.id] = queue
        if !queue.isEmpty, working.insert(terminal.id).inserted {
            Task { @MainActor in await work(on: terminal) }
        }
    }

    /// Files go beside the keys, so that typing goes on while they are on their way. One lot at a time for a terminal.
    func upload(_ files: [OutgoingFile], to terminal: RexTerminal) {
        guard uploads.value[terminal.id] == nil else { return toaster.show("Wait until the files before are sent.") }
        uploads.value[terminal.id] = UploadProgress(name: files[0].name, sent: 0, total: files.reduce(0) { $0 + $1.bytes.count })
        Task { @MainActor in
            do {
                try await rex.upload(files, to: terminal) { self.uploads.value[terminal.id] = $0 }
            } catch {
                print("RexAnywhere: upload failed: \(error)")               // a toast is soon gone
                tell(error, about: terminal)
            }
            uploads.value[terminal.id] = nil
        }
    }

    /// The terminal is being closed: what still waits for it is not wanted.
    func forget(_ terminalId: String) { queues.value[terminalId] = Array(waiting(for: terminalId).prefix(1)) }

    @MainActor
    private func work(on terminal: RexTerminal) async {
        while let piece = waiting(for: terminal.id).first {
            do {
                try await deliver(piece.what, to: terminal)
                answeredPrompts.value[terminal.id]?.at = now()
                arrivals[piece.number]?()
            } catch {
                if problem(error) != nil {
                    tell(error, about: terminal)
                    answeredPrompts.value[terminal.id] = nil      // the answer may not have arrived
                    queues.value[terminal.id] = waiting(for: terminal.id).filter { $0.number == piece.number }      // what was to follow it would make no sense
                }
            }
            arrivals[piece.number] = nil
            // After a scroll at once, also with more of it waiting: the finger is still on its way.
            if waiting(for: terminal.id).count <= 1 || piece.what.isScroll, let page = pages[terminal.id] { await page.read() }
            if waiting(for: terminal.id).first?.number == piece.number { queues.value[terminal.id]?.removeFirst() }
        }
        working.remove(terminal.id)
    }

    private func deliver(_ what: Sending.What, to terminal: RexTerminal) async throws {
        switch what {
        case .reply(let reply): try await rex.send(reply, to: terminal)
        case .typed(let text): try await rex.type(text, in: terminal)
        case .pasted(let text): try await rex.paste(text, to: terminal)
        case .key(let key): try await rex.press(key, in: terminal)
        case .letter(let letter): try await answer(letter, in: terminal)
        case .scrolled(let lines):
            try await rex.scroll(lines, in: terminal)
            // The program takes a moment to draw again.
            try await Task.sleep(nanoseconds: 80_000_000)
        case .latest(let lines): try await scrollToLatest(first: lines, in: terminal)
        }
    }

    /// Turns the wheel forward until the program stops moving (`LatestChase`), also after its page is left. A scroll that waits behind
    /// ends it: the person wants to go somewhere else.
    @MainActor
    private func scrollToLatest(first: Int, in terminal: RexTerminal) async throws {
        let before = try? await rex.screen(of: terminal)
        try await rex.scroll(first, in: terminal)
        guard let before else { return }
        let modes = try? await rex.modes(of: terminal)
        var chase = LatestChase(first: first, before: before, byArrows: modes.map { !$0.reportsMouse && $0.alternateScroll } ?? false)
        while true {
            try await Task.sleep(nanoseconds: Self.chasePause)
            // A terminal that can't be read any more, as one that was closed, has nowhere to be sent.
            guard let screen = try? await rex.screen(of: terminal) else { return }
            let behind = waiting(for: terminal.id).dropFirst()
            guard let more = chase.next(screen, isScrolledAgain: behind.contains { $0.what.isStep },
                                        isInputWaiting: behind.contains { !$0.what.isScroll }) else { return }
            if more > 0 { try await rex.scroll(more, in: terminal) }
        }
    }

    /// The answer to a yes-or-no question. A program that reads a line gets Enter with it. One that reads single keys would take that Enter
    /// as its next key, so there the letter goes alone, and Enter only if the question then stands there with the letter after it, as with
    /// a program that edits the line itself.
    private func answer(_ letter: String, in terminal: RexTerminal) async throws {
        if (try? await rex.readsLines(of: terminal)) ?? true { return try await rex.type(letter + "\r", in: terminal) }
        try await rex.type(letter, in: terminal)
        try await Task.sleep(nanoseconds: 500_000_000)
        // A program that has taken its key has often put the terminal back to lines by now.
        guard (try? await rex.readsLines(of: terminal)) == false, let screen = try? await rex.screen(of: terminal),
              Prompt.awaitsEnter(after: letter, in: screen.last(60).text) else { return }
        try await rex.press(TerminalKey(.enter), in: terminal)
    }

    private func dropWaitingScrolls(of terminalId: String) -> Int {
        let queue = waiting(for: terminalId)
        // A jump to the newest text stays: it is owed to the program.
        let dropped = queue.dropFirst().filter(\.what.isStep)
        guard !dropped.isEmpty else { return 0 }
        queues.value[terminalId] = Array(queue.prefix(1)) + queue.dropFirst().filter { !$0.what.isStep }
        return dropped.reduce(0) { if case .scrolled(let lines) = $1.what { $0 + lines } else { $0 } }
    }

    /// With the page gone, the message says which terminal it is about.
    private func tell(_ error: Error, about terminal: RexTerminal) {
        guard let why = problem(error) else { return }
        let title = [terminal.title, terminal.label, terminal.program].first { !$0.isEmpty } ?? "Terminal"
        toaster.show(pages[terminal.id] == nil ? "\(title): \(why)" : why)
    }
}

/// A question that was answered: the screen the answer was sent to, when it last arrived, and whether the card came back for it.
private struct Answered: Hashable {
    var prompt: Prompt
    var screen: String
    var at: TimeInterval
    var isBack = false
    var hasReturned: Bool
}
