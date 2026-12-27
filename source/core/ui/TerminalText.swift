import DataRexApi

/// One line about a terminal: what it waits for or says, else its program and directory.
public func terminalDetail(_ terminal: RexTerminal) -> String {
    let place = [terminal.program, terminal.directory].filter { !$0.isEmpty }.joined(separator: " · ")
    guard let status = terminal.status else { return place }
    let app = status.app.isEmpty ? terminal.program : status.app
    let doing: String
    switch status.state {
    case .blocked:
        switch status.waiting {
        case .permission: doing = "asks for permission"
        case .question: doing = "asks a question"
        case .auth: doing = "asks you to sign in"
        case nil: doing = "waits for you"
        }
    case .working: doing = status.progress.map { "working, \($0)%" } ?? "working"
    case .done: doing = "done"
    case .error: doing = "stopped with an error"
    case .idle: doing = "idle"
    }
    return ([app, doing].filter { !$0.isEmpty }.joined(separator: " ") + (status.message.isEmpty ? "" : ": \(status.message)"))
}

/// What the link to the server is, in a few words; empty while all is well.
public func linkText(_ link: RexLink) -> String {
    switch link {
    case .none: "Not connected"
    case .connecting(let address): "Connecting to \(address)…"
    case .connected: ""
    case .failed(_, let reason): reason
    }
}
