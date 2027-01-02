/// What a program in a terminal says it is doing (OSC 7501). Agents such as Claude Code and Codex report it.
public struct ProgramStatus: Hashable, Sendable, Codable {
    public enum State: String, Hashable, Sendable, Codable { case idle, working, done, blocked, error }
    /// What a blocked program waits for.
    public enum Waiting: String, Hashable, Sendable, Codable { case permission, question, auth }

    public var state: State
    public var waiting: Waiting?
    /// The program's own name for itself, such as `claude-code`.
    public var app: String
    public var title: String
    public var message: String
    /// 0 to 100, if the program said.
    public var progress: Int?

    public init(state: State, waiting: Waiting? = nil, app: String = "", title: String = "", message: String = "", progress: Int? = nil) {
        self.state = state
        self.waiting = waiting
        self.app = app
        self.title = title
        self.message = message
        self.progress = progress
    }

    /// From the result of `program_status`: the root record, or the first one, speaks for the terminal.
    public init?(records: JSONValue) {
        guard let record = records.array.first(where: { $0["id"].isNull }) ?? records.array.first else { return nil }
        self.init(state: State(rawValue: record["state"].string ?? "") ?? .idle, waiting: Waiting(rawValue: record["kind"].string ?? ""),
                  app: record["effective_app"].string ?? record["app"].string ?? "", title: record["title"].string ?? "", message: record["msg"].string ?? "",
                  progress: record["progress"].int)
    }
}

/// Without the sign an agent puts before its title to show that it works or waits, such as "✳ " or a spinner.
public func withoutStatusSymbol(_ title: String) -> String {
    guard let first = title.first?.unicodeScalars.first, title.dropFirst().first == " " else { return title }
    let category = first.properties.generalCategory
    let isSymbol = category == .otherSymbol || (category == .mathSymbol && first != "~") || "*·•".unicodeScalars.contains(first)
    return isSymbol ? String(title.dropFirst(2)) : title
}

/// One terminal: a block in a window. Rex.app shows it as a pane.
public struct RexTerminal: Hashable, Sendable, Codable, Identifiable {
    public var id: String
    public var sessionId: String
    public var windowId: String
    /// The label of the tab it is in: the name a person gave the tab, or Rex's own for it.
    public var tabLabel: String
    /// The name a person gave it, or Rex's own for it.
    public var label: String
    /// What its program set as the terminal's title.
    public var title: String
    /// The program in front, such as `zsh` or `claude`.
    public var program: String
    public var directory: String
    public var status: ProgramStatus?

    public init(id: String, sessionId: String, windowId: String, label: String = "", title: String = "", program: String = "", directory: String = "", status: ProgramStatus? = nil, tabLabel: String = "") {
        self.id = id
        self.sessionId = sessionId
        self.windowId = windowId
        self.label = label
        self.title = title
        self.program = program
        self.directory = directory
        self.status = status
        self.tabLabel = tabLabel
    }

    /// What was written before there was a tab label still reads.
    public init(from decoder: any Decoder) throws {
        let values = try decoder.container(keyedBy: CodingKeys.self)
        self.init(id: try values.decode(String.self, forKey: .id), sessionId: try values.decode(String.self, forKey: .sessionId),
                  windowId: try values.decode(String.self, forKey: .windowId), label: try values.decode(String.self, forKey: .label),
                  title: try values.decode(String.self, forKey: .title), program: try values.decode(String.self, forKey: .program),
                  directory: try values.decode(String.self, forKey: .directory), status: try values.decodeIfPresent(ProgramStatus.self, forKey: .status),
                  tabLabel: try values.decodeIfPresent(String.self, forKey: .tabLabel) ?? "")
    }

    /// The best name there is to show.
    public var name: String { [title, label, program].first { !$0.isEmpty } ?? "Terminal" }
    /// Waiting for a person: for a permission, an answer or a password.
    public var needsYou: Bool { status?.state == .blocked }
    public var isWorking: Bool { status?.state == .working }
    /// An agent, or any program that reports what it does; a plain shell doesn't.
    public var isAgent: Bool { status != nil }
}

/// A tab of a session.
public struct RexWindow: Hashable, Sendable, Codable, Identifiable {
    public var id: String
    public var label: String
    public var terminals: [RexTerminal]

    public init(id: String, label: String = "", terminals: [RexTerminal] = []) {
        self.id = id
        self.label = label
        self.terminals = terminals
    }
}

/// A group of related work, such as one project. It keeps running on the server whether or not anything looks at it.
public struct RexSession: Hashable, Sendable, Codable, Identifiable {
    public var id: String
    public var label: String
    /// Of the view it was read from: a larger one is newer. -1 before the first view.
    public var revision: Int
    public var activeWindowId: String?
    public var windows: [RexWindow]

    public init(id: String, label: String = "", revision: Int = -1, activeWindowId: String? = nil, windows: [RexWindow] = []) {
        self.id = id
        self.label = label
        self.revision = revision
        self.activeWindowId = activeWindowId
        self.windows = windows
    }

    public var terminals: [RexTerminal] { windows.flatMap(\.terminals) }
}

/// Everything on a server, as far as it has been read. The functions return the next one; nothing here talks to a server.
public struct RexSnapshot: Hashable, Sendable {
    public var sessions: [RexSession] = []

    public init(sessions: [RexSession] = []) { self.sessions = sessions }

    public var terminals: [RexTerminal] { sessions.flatMap(\.terminals) }
    public var needingYou: [RexTerminal] { terminals.filter(\.needsYou) }

    public func terminal(_ id: String) -> RexTerminal? { terminals.first { $0.id == id } }

    /// With the sessions of `session.list` or `session.attach_all`, in their order. What is already known of a session stays.
    public func listing(_ sessions: JSONValue) -> RexSnapshot {
        RexSnapshot(sessions: sessions.array.compactMap { listed in
            guard let id = listed["session_id"].string else { return nil }
            var session = self.sessions.first { $0.id == id } ?? RexSession(id: id)
            session.label = listed["label"].string ?? session.label
            return session
        })
    }

    public func adding(session listed: JSONValue) -> RexSnapshot {
        guard let id = listed["session_id"].string, !sessions.contains(where: { $0.id == id }) else { return self }
        return RexSnapshot(sessions: sessions + [RexSession(id: id, label: listed["label"].string ?? "")])
    }

    /// Whether the result of `session.view` shows a session with no block of any kind, `closed` aside, which may still be listed. False for
    /// an answer that is no session's.
    public static func holdsNothing(_ view: JSONValue, but closed: String) -> Bool {
        guard view["session_id"].string != nil else { return false }     // the server leaves out `windows` when there are none
        let blocks = view["windows"].array.flatMap { $0["layers"].array.flatMap { $0["blocks"].array } }
        return blocks.allSatisfy { $0["block_id"].string == closed }
    }

    public func removing(session id: String) -> RexSnapshot { RexSnapshot(sessions: sessions.filter { $0.id != id }) }

    /// With the result of `session.view`, unless it is older than what is here. Only terminals are kept, and what is known about each stays.
    public func viewing(_ view: JSONValue) -> RexSnapshot {
        guard let id = view["session_id"].string, let index = sessions.firstIndex(where: { $0.id == id }) else { return self }
        let revision = view["revision"].int ?? 0, known = Dictionary(sessions[index].terminals.map { ($0.id, $0) }, uniquingKeysWith: { $1 })
        guard revision >= sessions[index].revision else { return self }
        var next = self
        next.sessions[index] = RexSession(id: id, label: view["label"].string ?? sessions[index].label, revision: revision, activeWindowId: view["active_window_id"].string,
                                          windows: view["windows"].array.compactMap { window in
            guard let windowId = window["window_id"].string else { return nil }
            let blocks = window["layers"].array.flatMap { $0["state"].string == "minimized" ? [] : $0["blocks"].array }
            let tabLabel = window["label"].string ?? ""
            return RexWindow(id: windowId, label: tabLabel, terminals: blocks.compactMap { block in
                guard let blockId = block["block_id"].string, block["creator_name"].string == "com.superlogical.terminal" else { return nil }
                var terminal = known[blockId] ?? RexTerminal(id: blockId, sessionId: id, windowId: windowId)
                terminal.sessionId = id
                terminal.windowId = windowId
                terminal.tabLabel = tabLabel
                terminal.label = block["label"].string ?? ""
                return terminal
            })
        })
        return next
    }

    /// With one terminal changed, wherever it is.
    public func updating(terminal id: String, _ change: (inout RexTerminal) -> Void) -> RexSnapshot {
        var next = self
        for s in next.sessions.indices {
            for w in next.sessions[s].windows.indices {
                for t in next.sessions[s].windows[w].terminals.indices where next.sessions[s].windows[w].terminals[t].id == id {
                    change(&next.sessions[s].windows[w].terminals[t])
                }
            }
        }
        return next
    }

    public func relabeling(session id: String, _ label: String) -> RexSnapshot {
        var next = self
        for index in next.sessions.indices where next.sessions[index].id == id { next.sessions[index].label = label }
        return next
    }
}
