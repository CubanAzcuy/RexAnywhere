import DataRexApi

/// The second line of a terminal's row: what its program says, else what it is doing. Empty for a program that reports nothing.
public func terminalDetail(_ terminal: RexTerminal) -> String {
    guard let status = terminal.status else { return "" }
    if !status.message.isEmpty { return status.message.split(whereSeparator: \.isNewline).joined(separator: " ") }
    switch status.state {
    case .blocked:
        switch status.waiting {
        case .permission: return "Asks for permission"
        case .question: return "Asks a question"
        case .auth: return "Asks you to sign in"
        case nil: return "Waits for you"
        }
    case .working: return status.progress.map { "Working \($0)%" } ?? "Working"
    case .done: return "Done"
    case .error: return "Stopped with an error"
    case .idle: return ""
    }
}

/// What the link to the server is, in a few words; empty while all is well.
public func linkText(_ link: RexLink) -> String {
    switch link {
    case .none: "Not connected"
    case .connecting(let address): "Connecting to \(withoutPassword(address))…"
    case .connected: ""
    case .failed(_, let reason): reason
    }
}
