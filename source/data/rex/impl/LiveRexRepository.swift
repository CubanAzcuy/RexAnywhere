import CoreWebSocket
import DataRexApi
import Foundation
import SafeDI
import SwiftMultiplatformRuntime

/// Speaks the Rex protocol to the server: one control connection, which it opens again when it is lost.
@Instantiable(fulfillingAdditionalTypes: [RexRepository.self])
public final class LiveRexRepository: RexRepository, Instantiable, @unchecked Sendable {
    @Received private let webSockets: any WebSocketDialer
    @Received private let rexClient: RexClient

    private let linkState = mutableStateOf(RexLink.none)
    private let snapshotState = mutableStateOf(RexSnapshot())
    /// The first read of a server, while it goes on. It is shown when it is whole: rows that appeared bare and grew, one request after
    /// the other, moved under a finger that was about to tap one.
    private var firstRead: RexSnapshot?
    private var control: RexControl?
    /// Where `control` goes, for the data connections.
    private var endpoint: RexEndpoint?
    private var work: Task<Void, Never>?
    /// How much of a long screen is read, escape sequences included, and how much of that is kept.
    private let tailBytes = 96 * 1024
    private let glanceBytes = 2 * 1024
    private let paletteBytes = 12 * 1024
    /// What one fetch of earlier lines reads, and how far into the lines already held it reaches.
    private let chunkBytes = 48 * 1024
    private let overlapBytes = 16 * 1024
    private let lastScreens = SeenScreens()
    /// The modes of each terminal at the last look, and when that was.
    private let lastModes = SeenModes()
    private let copies = CopyListeners()
    private let maxLines = 1500

    public init(webSockets: any WebSocketDialer, rexClient: RexClient) {
        self.webSockets = webSockets
        self.rexClient = rexClient
    }

    public var onChange: (() -> Void)?

    public private(set) var link: RexLink {
        get { linkState.value }
        set {
            guard newValue != linkState.value else { return }
            linkState.value = newValue
            onChange?()
        }
    }

    public private(set) var snapshot: RexSnapshot {
        get { snapshotState.value }
        set {
            guard newValue != snapshotState.value else { return }
            snapshotState.value = newValue
            onChange?()
        }
    }

    public func connect(to address: String) {
        disconnect()
        link = .connecting(address)
        work = Task { @MainActor [weak self] in await self?.stayConnected(to: address) }
    }

    public func disconnect() {
        work?.cancel()
        work = nil
        control?.close()
        control = nil
        link = .none
        firstRead = nil
        snapshot = RexSnapshot()
    }

    @MainActor
    private func stayConnected(to address: String) async {
        guard let endpoint = RexEndpoint(address) else {
            link = .failed(address, reason: "That is not an address.")
            return
        }
        self.endpoint = endpoint
        var token: String?
        while !Task.isCancelled {
            do {
                let control = try await RexControl.open(webSockets, endpoint, client: rexClient, reconnectToken: token)
                guard !Task.isCancelled else { return control.close() }
                self.control = control
                token = control.welcome.reconnectToken
                try await readEverything(control)
                guard !Task.isCancelled else { return }
                link = .connected(address)
                for await event in control.events {
                    guard !Task.isCancelled else { return }
                    await handle(event, control)
                }
                guard !Task.isCancelled else { return }
                link = .connecting(address)
            } catch {
                guard !Task.isCancelled else { return }
                firstRead = nil
                link = .failed(address, reason: describe(error))
                // A certificate that does not pass will not pass in two seconds either: the person has to look, and connects again.
                if case WebSocketError.certificate = error { return }
                // Nor a password, and a proxy may shut out who keeps trying a wrong one.
                if (error as? RexFailure)?.code == RexFailure.signIn { return }
            }
            control?.close()
            control = nil
            try? await Task.sleep(nanoseconds: 2_000_000_000)
        }
    }

    @MainActor
    private func readEverything(_ control: RexControl) async throws {
        // Events start with this call, so nothing that happens from here on is missed; a change seen twice does no harm.
        let listed = try await control.call("session.attach_all", ["event_scope": "all"])
        // After a lost link what was last seen stays on the screen, and changes where it stands.
        if snapshot.sessions.isEmpty { firstRead = snapshot.listing(listed["sessions"]) } else { snapshot = snapshot.listing(listed["sessions"]) }
        // All of each again: what a program said while the link was down is not repeated.
        for session in current.sessions { await readView(of: session.id, control, again: true) }
        // Cancelled: `firstRead` is another connection's by now, or nobody's.
        guard !Task.isCancelled, let read = firstRead else { return }
        firstRead = nil
        snapshot = read
    }

    /// What is known of the server: what is shown, or what the first read has so far.
    private var current: RexSnapshot { firstRead ?? snapshot }

    @MainActor
    private func change(_ next: (RexSnapshot) -> RexSnapshot) {
        if let read = firstRead { firstRead = next(read) } else { snapshot = next(snapshot) }
    }

    @MainActor
    private func readView(of sessionId: String, _ control: RexControl, again: Bool = false) async {
        guard let view = try? await control.call("session.view", ["session_id": .string(sessionId)]) else { return }
        let known = Set(current.terminals.map(\.id))
        change { $0.viewing(view) }
        for terminal in current.sessions.first(where: { $0.id == sessionId })?.terminals ?? [] where again || !known.contains(terminal.id) || terminal.program.isEmpty {
            await readDetails(of: terminal, control)
        }
    }

    @MainActor
    private func readDetails(of terminal: RexTerminal, _ control: RexControl, only parts: Set<String> = ["status", "title", "process"]) async {
        let prefix = "com.superlogical.terminal."
        async let status = parts.contains("status") ? try? control.callBlock(prefix + "program_status", session: terminal.sessionId, block: terminal.id) : nil
        async let title = parts.contains("title") ? try? control.callBlock(prefix + "title", session: terminal.sessionId, block: terminal.id) : nil
        async let process = parts.contains("process") ? try? control.callBlock(prefix + "process", session: terminal.sessionId, block: terminal.id) : nil
        let (newStatus, newTitle, newProcess) = await (status, title, process)
        change { $0.updating(terminal: terminal.id) {
            if let newStatus { $0.status = ProgramStatus(records: newStatus["records"]) }
            // Kept without the sign: a spinner turning in it would change the snapshot many times a second and show nothing new.
            if let newTitle { $0.title = withoutStatusSymbol(newTitle["title"].string ?? "") }
            if let front = newProcess?["foreground"] ?? newProcess?["child"], !front.isNull {
                $0.program = front["name"].string ?? ""
                $0.directory = shortened(front["cwd"].string ?? "", home: newProcess?["home"].string ?? "")
            }
        } }
    }

    @MainActor
    private func handle(_ event: RexEvent, _ control: RexControl) async {
        switch event.type {
        case "session_created": 
            snapshot = snapshot.adding(session: event.payload["session"])
            if let id = event.payload["session"]["session_id"].string { await readView(of: id, control) }
        case "session_destroyed":
            if let id = event.payload["session_id"].string { snapshot = snapshot.removing(session: id) }
        case "session_label_changed":
            if let id = event.sessionId { snapshot = snapshot.relabeling(session: id, event.payload["label"].string ?? "") }
        case "session_view_changed":
            guard let id = event.sessionId, let session = snapshot.sessions.first(where: { $0.id == id }) else { return }
            if (event.payload["revision"].int ?? .max) > session.revision { await readView(of: id, control) }
        case "block_event":
            if event.payload["name"].string == "clipboard_written", let id = event.payload["block_id"].string {
                let copied = event.payload["payload"]
                copies.send(ProgramCopy(terminalId: id, id: copied["id"].int, text: copied["text"].string, bytes: copied["bytes"].int ?? 0))
                return
            }
            guard let id = event.payload["block_id"].string, let terminal = snapshot.terminal(id) else { return }
            switch event.payload["name"].string {
            case "program_status_changed", "program_status_removed": await readDetails(of: terminal, control, only: ["status"])
            case "title_changed": await readDetails(of: terminal, control, only: ["title"])
            case "process_changed", "pwd_changed", "child_exited": await readDetails(of: terminal, control, only: ["process"])
            default: break
            }
        default: break
        }
    }

    // What a person does. Each needs the connection, and says so when there is none.

    private func connection() throws -> RexControl {
        guard let control, control.closed == nil else { throw RexConnectionError.closed(code: 1006, reason: "not connected") }
        return control
    }

    /// Asks for little while nothing changes: the size of the whole text and its last lines. Only when one of them differs is the
    /// tail read again. A terminal that stands still costs a few kilobytes a look instead of a couple of hundred, which a phone
    /// on a slow line feels.
    public func screen(of terminal: RexTerminal) async throws -> TerminalScreen {
        let control = try connection(), prefix = "com.superlogical.terminal."
        let first = try await control.callBlock(prefix + "format", session: terminal.sessionId, block: terminal.id,
                                                ["format": "vt", "trim": true, "extra_palette": true, "max_bytes": .number(Double(glanceBytes))])
        // With an id there is more than this answer holds. `max_bytes` counts the text as JSON, so that can be so for a short text too.
        guard let id = first["id"].int, let total = first["total"].int else { return TerminalScreen(vt: first["content"].string ?? "").last(maxLines) }
        let end = try await read(control, terminal, blob: id, from: max(0, total - glanceBytes), bytes: glanceBytes)
        let seen = lastScreens.value(for: terminal.id)
        // A program that was just scrolled can show other lines with the same size and the same end.
        if let seen, seen.total == total, seen.end == end, !lastScreens.wasScrolled(terminal.id) { return seen.screen }

        let offset = max(0, total - tailBytes)
        let text = try await read(control, terminal, blob: id, from: offset, bytes: tailBytes)
        let whole = offset > 0 ? fromFirstWholeLine(text) : text, kept = lastRawLines(whole, maxLines)
        var screen = TerminalScreen(vt: kept)
        screen.start = offset + text.utf8.count - kept.utf8.count
        // The palette stands at the start, which a tail doesn't have. It is read once for a terminal.
        if screen.palette == nil {
            if let palette = seen?.palette { screen.palette = palette }
            else { screen.palette = TerminalScreen(vt: try await read(control, terminal, blob: id, from: 0, bytes: paletteBytes)).palette }
        }
        lastScreens.set(SeenScreen(total: total, end: end, screen: screen, palette: screen.palette), for: terminal.id)
        return screen
    }

    public func earlier(of terminal: RexTerminal, before start: Int) async throws -> TerminalScreen {
        let control = try connection()
        // The same text as `screen(of:)` reads, so that the places in it are the same.
        let first = try await control.callBlock("com.superlogical.terminal.format", session: terminal.sessionId, block: terminal.id,
                                                ["format": "vt", "trim": true, "extra_palette": true, "max_bytes": .number(Double(glanceBytes))])
        guard let id = first["id"].int, let total = first["total"].int else { return TerminalScreen(vt: first["content"].string ?? "") }
        let from = max(0, start - chunkBytes), end = min(total, start + overlapBytes)
        var bytes: [UInt8] = []
        while from + bytes.count < end {
            let part = try await read(control, terminal, blob: id, from: from + bytes.count, bytes: end - from - bytes.count)
            if part.isEmpty { break }
            bytes += part.utf8
        }
        let text = String(decoding: bytes.prefix(max(0, end - from)), as: UTF8.self)
        let whole = from > 0 ? fromFirstWholeLine(text) : text
        var screen = TerminalScreen(vt: whole)
        screen.start = from > 0 ? from + text.utf8.count - whole.utf8.count : 0
        screen.palette = lastScreens.value(for: terminal.id)?.palette
        return screen
    }

    public func text(of terminal: RexTerminal, unwrapped: Bool) async throws -> String {
        let control = try connection()
        var arguments: [String: JSONValue] = ["format": "text", "trim": true, "max_bytes": .number(Double(glanceBytes))]
        if unwrapped { arguments["unwrap"] = true }
        let first = try await control.callBlock("com.superlogical.terminal.format", session: terminal.sessionId, block: terminal.id, .object(arguments))
        guard let id = first["id"].int, let total = first["total"].int else { return lastLines(first["content"].string ?? "", maxLines) }
        let offset = max(0, total - tailBytes)
        let text = try await read(control, terminal, blob: id, from: offset, bytes: tailBytes)
        return lastLines(offset > 0 ? fromFirstWholeLine(text) : text, maxLines)
    }

    public func programCopies() -> AsyncStream<ProgramCopy> { copies.stream() }

    public func text(of copy: ProgramCopy, in terminal: RexTerminal) async throws -> String {
        if let text = copy.text { return text }
        guard copy.bytes > 0 else { return "" }
        var arguments: [String: JSONValue] = ["max_bytes": .number(983040)]
        if let id = copy.id { arguments["id"] = .number(Double(id)) }
        var text = "", offset = 0
        while true {
            arguments["offset"] = .number(Double(offset))
            let part = try await connection().callBlock("com.superlogical.terminal.clipboard_read", session: terminal.sessionId, block: terminal.id, .object(arguments))
            let data = part["data"].string ?? ""
            text += data
            offset += data.utf8.count
            if part["eof"].bool != false || data.isEmpty { return text }
            if let id = part["id"].int { arguments["id"] = .number(Double(id)) }
        }
    }

    private func read(_ control: RexControl, _ terminal: RexTerminal, blob id: Int, from offset: Int, bytes: Int) async throws -> String {
        // An escape is six bytes in JSON, so this holds all of `bytes` whatever is in it.
        let part = try await control.callBlock("com.superlogical.terminal.blob_read", session: terminal.sessionId, block: terminal.id,
                                               ["id": .number(Double(id)), "offset": .number(Double(offset)), "max_bytes": .number(Double(bytes * 6))])
        return part["data"].string ?? ""
    }

    public func modes(of terminal: RexTerminal) async throws -> TerminalModes {
        let answer = try await connection().callBlock("com.superlogical.terminal.modes", session: terminal.sessionId, block: terminal.id)
        let modes = TerminalModes(answer)
        lastModes.set(modes, for: terminal.id)
        return modes
    }

    public func readsLines(of terminal: RexTerminal) async throws -> Bool {
        let answer = try await connection().callBlock("com.superlogical.terminal.input_mode", session: terminal.sessionId, block: terminal.id)
        return answer["canonical"].bool != false
    }

    public func scroll(_ lines: Int, in terminal: RexTerminal) async throws {
        // A program that ended a moment ago must not get its wheel typed into the shell, so only a fresh look counts.
        let modes: TerminalModes = if let fresh = lastModes.value(for: terminal.id, noOlderThan: 1) { fresh } else { try await self.modes(of: terminal) }
        let input = modes.scrollInput(lines)
        guard !input.isEmpty else { return }
        lastScreens.scrolled(terminal.id)
        try await type(input, in: terminal)
    }

    public func send(_ text: String, to terminal: RexTerminal) async throws {
        if !text.isEmpty {
            try await paste(text, to: terminal)
            // A program that reads a paste takes a moment to show it; an Enter in the same instant can be taken as part of it.
            try await Task.sleep(nanoseconds: 150_000_000)
        }
        try await press(TerminalKey(.enter), in: terminal)
    }

    public func type(_ text: String, in terminal: RexTerminal) async throws {
        try await connection().callBlock("com.superlogical.terminal.write", session: terminal.sessionId, block: terminal.id, ["data": .string(text)])
    }

    public func paste(_ text: String, to terminal: RexTerminal) async throws {
        try await connection().call("block.event", ["session_id": .string(terminal.sessionId), "block_id": .string(terminal.id), "event": ["type": "paste", "payload": ["text": .string(text)]]])
    }

    public func press(_ key: TerminalKey, in terminal: RexTerminal) async throws {
        guard let event = key.event else { throw RexFailure(code: "bad_request", message: "Rex has no key for \(key.label).", status: 400) }
        try await connection().call("client.key", ["session_id": .string(terminal.sessionId), "block_id": .string(terminal.id), "key": event])
    }

    public func upload(_ files: [OutgoingFile], to terminal: RexTerminal, progress: @escaping @MainActor (UploadProgress) -> Void) async throws {
        if let refusal = Uploads.refusal(files) { throw RexFailure(code: "too_large", message: refusal, status: 413) }
        // A ticket is only given to a client of the session, which `session.attach_all` doesn't make this one.
        let control = try connection(), session: JSONValue = ["session_id": .string(terminal.sessionId)]
        try await control.call("session.attach", session)
        do {
            try await transfer(files, to: terminal, progress: progress)
        } catch {
            _ = try? await control.call("session.detach", session)
            throw error
        }
        _ = try? await control.call("session.detach", session)
    }

    private func transfer(_ files: [OutgoingFile], to terminal: RexTerminal, progress: @escaping @MainActor (UploadProgress) -> Void) async throws {
        let total = files.reduce(0) { $0 + $1.bytes.count }
        // Files with one batch have their paths typed together, once the last of them is there.
        let batch = files.count > 1 ? UUID().uuidString.lowercased() : nil
        var before = 0
        for (index, file) in files.enumerated() {
            var arguments: [String: JSONValue] = ["ref": .string("upload:" + UUID().uuidString.lowercased()), "name": .string(file.name),
                                                  "size": .number(Double(file.bytes.count))]
            if let batch {
                arguments["batch"] = .string(batch)
                arguments["index"] = .number(Double(index))
                arguments["count"] = .number(Double(files.count))
            }
            await progress(UploadProgress(name: file.name, sent: before, total: total))
            let reserved: JSONValue
            do {
                reserved = try await connection().callBlock("com.superlogical.terminal.upload_begin", session: terminal.sessionId, block: terminal.id, .object(arguments))
            } catch let failure as RexFailure {
                throw refusedUpload(failure, of: file.name)
            }
            guard let endpoint else { throw RexConnectionError.closed(code: 1006, reason: "not connected") }
            try await RexData.send(file.bytes, ticket: reserved["ticket"].string ?? "", to: endpoint, webSockets) { [before] sent in
                await progress(UploadProgress(name: file.name, sent: before + sent, total: total))
            }
            before += file.bytes.count
        }
    }

    public func newSession(label: String, _ program: TerminalProgram) async throws -> String {
        var arguments: [String: JSONValue] = ["initial_windows": [["layout": layout(program)]]]
        if !label.isEmpty { arguments["label"] = .string(label) }
        let made = try await connection().call("session.create", .object(arguments))
        guard let id = made["initial_windows"].array.first?["block_ids"].array.first?.string else { throw RexFailure(code: "internal", message: "The server made no terminal.", status: 500) }
        return id
    }

    public func newWindow(in sessionId: String, _ program: TerminalProgram) async throws -> String {
        let made = try await connection().call("session.new_window", ["session_id": .string(sessionId), "layout": layout(program), "focus": false])
        guard let id = made["block_ids"].array.first?.string else { throw RexFailure(code: "internal", message: "The server made no terminal.", status: 500) }
        return id
    }

    private func layout(_ program: TerminalProgram) -> JSONValue {
        var options: [String: JSONValue] = [:]
        if !program.directory.isEmpty { options["cwd"] = .string(program.directory) }
        // Typed into the shell, so it is found as it would be by hand, and the shell is still there when it ends.
        if !program.command.isEmpty { options["initial_input"] = .string(program.command + "\n") }
        return ["block": ["flavor": "com.superlogical.terminal.shell", "options": .object(options)]]
    }

    public func rename(window: RexWindow, in sessionId: String, to label: String) async throws {
        try await connection().call("session.set_window_label", ["session_id": .string(sessionId), "window_id": .string(window.id), "label": .string(label)])
    }

    /// A session this leaves with nothing in it is closed too. Asked of the server and not of what is listed, which leaves out minimized
    /// terminals and blocks of other kinds, such as a forward's.
    public func close(_ terminal: RexTerminal) async throws {
        let control = try connection()
        try await control.call("block.close", ["session_id": .string(terminal.sessionId), "block_id": .string(terminal.id)])
        // The terminal is closed: a failure from here on is not told. A server that ends an emptied session itself answers neither.
        guard let view = try? await control.call("session.view", ["session_id": .string(terminal.sessionId)]), RexSnapshot.holdsNothing(view, but: terminal.id) else { return }
        _ = try? await control.call("session.destroy", ["session_id": .string(terminal.sessionId)])
    }

    public func close(session id: String) async throws {
        try await connection().call("session.destroy", ["session_id": .string(id)])
    }
}

/// Why the server didn't reserve an upload, in words for a person.
func refusedUpload(_ failure: RexFailure, of name: String) -> RexFailure {
    let message = switch failure.code {
    case "too_large": "\(name) is too large for the server."
    case "conflict": "The server has too many uploads waiting. Try again in a moment."
    case "method_not_found": "This Rex server is too old to take files."
    default: "Couldn't send \(name): \(describe(failure))"
    }
    return RexFailure(code: failure.code, message: message, status: failure.status)
}

/// `~/code/app` for a directory in the home directory.
func shortened(_ directory: String, home: String) -> String {
    guard !home.isEmpty, directory == home || directory.hasPrefix(home + "/") else { return directory }
    return "~" + directory.dropFirst(home.count)
}

/// The last `count` lines, without the empty ones at the end.
func lastLines(_ text: String, _ count: Int) -> String {
    var lines = text.replacingOccurrences(of: "\r", with: "").split(separator: "\n", omittingEmptySubsequences: false)
    while lines.last?.allSatisfy(\.isWhitespace) == true { lines.removeLast() }
    return lines.suffix(count).joined(separator: "\n")
}

/// The last `count` lines of a text with escape sequences, as they stand in it.
func lastRawLines(_ text: String, _ count: Int) -> String {
    let scalars = text.unicodeScalars
    var index = scalars.endIndex, seen = 0
    // A line break at the very end closes the last line.
    if scalars.last == "\n" { seen = -1 }
    while index > scalars.startIndex {
        let before = scalars.index(before: index)
        if scalars[before] == "\n" {
            seen += 1
            if seen == count { return String(scalars[index...]) }
        }
        index = before
    }
    return text
}

/// A tail starts anywhere, also inside an escape sequence: from its first whole line, or else from its first sequence.
func fromFirstWholeLine(_ tail: String) -> String {
    let scalars = tail.unicodeScalars
    if let end = scalars.firstIndex(of: "\n") { return String(scalars[scalars.index(after: end)...]) }
    return scalars.firstIndex(of: "\u{1B}").map { String(scalars[$0...]) } ?? tail
}

/// What a terminal showed at the last look, to tell whether it has to be read again.
struct SeenScreen {
    var total: Int
    var end: String
    var screen: TerminalScreen
    var palette: TerminalPalette?
}

final class SeenScreens: @unchecked Sendable {
    private let lock = NSLock()
    private var screens: [String: SeenScreen] = [:]
    private var scrolls: [String: Date] = [:]

    func scrolled(_ terminal: String) {
        lock.lock(); defer { lock.unlock() }
        scrolls[terminal] = Date()
    }

    /// Within the last seconds, in which the program draws again.
    func wasScrolled(_ terminal: String) -> Bool {
        lock.lock(); defer { lock.unlock() }
        return scrolls[terminal].map { -$0.timeIntervalSinceNow < 3 } ?? false
    }

    func value(for terminal: String) -> SeenScreen? {
        lock.lock(); defer { lock.unlock() }
        return screens[terminal]
    }

    func set(_ seen: SeenScreen, for terminal: String) {
        lock.lock(); defer { lock.unlock() }
        screens[terminal] = seen
    }
}

/// Who wants to hear what programs copy.
final class CopyListeners: @unchecked Sendable {
    private let lock = NSLock()
    private var listeners: [Int: AsyncStream<ProgramCopy>.Continuation] = [:]
    private var count = 0

    func stream() -> AsyncStream<ProgramCopy> {
        let (stream, continuation) = AsyncStream<ProgramCopy>.makeStream()
        lock.lock(); defer { lock.unlock() }
        count += 1
        let number = count
        listeners[number] = continuation
        continuation.onTermination = { [weak self] _ in self?.remove(number) }
        return stream
    }

    func send(_ copy: ProgramCopy) {
        lock.lock()
        let now = Array(listeners.values)
        lock.unlock()
        for listener in now { listener.yield(copy) }
    }

    private func remove(_ number: Int) {
        lock.lock(); defer { lock.unlock() }
        listeners[number] = nil
    }
}

final class SeenModes: @unchecked Sendable {
    private let lock = NSLock()
    private var modes: [String: (modes: TerminalModes, at: Date)] = [:]

    func value(for terminal: String, noOlderThan seconds: TimeInterval) -> TerminalModes? {
        lock.lock(); defer { lock.unlock() }
        return modes[terminal].flatMap { -$0.at.timeIntervalSinceNow <= seconds ? $0.modes : nil }
    }

    func set(_ new: TerminalModes, for terminal: String) {
        lock.lock(); defer { lock.unlock() }
        modes[terminal] = (new, Date())
    }
}
