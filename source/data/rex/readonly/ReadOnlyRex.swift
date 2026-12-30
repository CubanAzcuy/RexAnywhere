import DataRexApi

/// What a read-only connection answers to anything that would change the server.
public struct ReadOnlyRefusal: Error, Equatable, CustomStringConvertible {
    public init() {}
    public var description: String { "Read only: nothing is sent to this server." }
}

/// Another repository, looked at and never written to: it connects, lists and reads terminals, and refuses everything that types,
/// presses, pastes, uploads, scrolls a program, or makes, renames or closes something. For looking at a server that is in use.
public final class ReadOnlyRex: RexRepository {
    private let rex: any RexRepository
    /// How often something was refused, for a test.
    public private(set) var refused = 0

    public init(_ rex: any RexRepository) { self.rex = rex }

    public var link: RexLink { rex.link }
    public var snapshot: RexSnapshot { rex.snapshot }
    public var onChange: (() -> Void)? {
        get { rex.onChange }
        set { rex.onChange = newValue }
    }

    public func connect(to address: String) { rex.connect(to: address) }
    public func disconnect() { rex.disconnect() }

    public func screen(of terminal: RexTerminal) async throws -> TerminalScreen { try await rex.screen(of: terminal) }
    public func earlier(of terminal: RexTerminal, before start: Int) async throws -> TerminalScreen { try await rex.earlier(of: terminal, before: start) }
    public func text(of terminal: RexTerminal, unwrapped: Bool) async throws -> String { try await rex.text(of: terminal, unwrapped: unwrapped) }
    public func programCopies() -> AsyncStream<ProgramCopy> { rex.programCopies() }
    public func text(of copy: ProgramCopy, in terminal: RexTerminal) async throws -> String { try await rex.text(of: copy, in: terminal) }
    public func modes(of terminal: RexTerminal) async throws -> TerminalModes { try await rex.modes(of: terminal) }
    public func readsLines(of terminal: RexTerminal) async throws -> Bool { try await rex.readsLines(of: terminal) }

    public func scroll(_ lines: Int, in terminal: RexTerminal) async throws { throw refusal() }
    public func send(_ text: String, to terminal: RexTerminal) async throws { throw refusal() }
    public func type(_ text: String, in terminal: RexTerminal) async throws { throw refusal() }
    public func paste(_ text: String, to terminal: RexTerminal) async throws { throw refusal() }
    public func press(_ key: TerminalKey, in terminal: RexTerminal) async throws { throw refusal() }
    public func upload(_ files: [OutgoingFile], to terminal: RexTerminal, progress: @escaping @MainActor (UploadProgress) -> Void) async throws { throw refusal() }
    public func newSession(label: String, _ program: TerminalProgram) async throws -> String { throw refusal() }
    public func newWindow(in sessionId: String, _ program: TerminalProgram) async throws -> String { throw refusal() }
    public func rename(window: RexWindow, in sessionId: String, to label: String) async throws { throw refusal() }
    public func close(_ terminal: RexTerminal) async throws { throw refusal() }
    public func close(session id: String) async throws { throw refusal() }

    private func refusal() -> ReadOnlyRefusal {
        refused += 1
        return ReadOnlyRefusal()
    }
}
