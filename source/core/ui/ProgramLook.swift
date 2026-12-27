import DataRexApi

/// How a program is shown: a short name, one or two characters for its badge, and the badge's colours (0xAARRGGBB).
public struct ProgramLook: Hashable, Sendable {
    public var name: String
    public var glyph: String
    public var background: UInt32
    public var foreground: UInt32

    public init(name: String, glyph: String, background: UInt32, foreground: UInt32 = 0xFFFFFFFF) {
        self.name = name
        self.glyph = glyph
        self.background = background
        self.foreground = foreground
    }
}

/// From what the program says it is, else from the name of the process in front.
public func programLook(_ terminal: RexTerminal) -> ProgramLook {
    let app = terminal.status?.app ?? ""
    var name = Substring(app.isEmpty ? terminal.program : app)
    name = name.split(separator: "/").last ?? ""
    if name.hasPrefix("-") { name = name.dropFirst() }          // a login shell
    let own = String(name)
    switch own.lowercased() {
    case "claude", "claude-code": return ProgramLook(name: "Claude Code", glyph: "✳", background: 0xFFD97757)
    case "codex": return ProgramLook(name: "Codex", glyph: "◎", background: 0xFF1A1A1A)
    case "gemini": return ProgramLook(name: "Gemini", glyph: "✦", background: 0xFF4285F4)
    case "opencode": return ProgramLook(name: "OpenCode", glyph: "▣", background: 0xFF3B3B45)
    case "pi": return ProgramLook(name: "Pi", glyph: "π", background: 0xFF7C5CFF)
    case "nvim": return ProgramLook(name: "Neovim", glyph: "N", background: 0xFF2F7FD1)
    case "vim", "vi": return ProgramLook(name: "Vim", glyph: "V", background: 0xFF2F7FD1)
    case "git", "lazygit": return ProgramLook(name: "Git", glyph: "±", background: 0xFF2F9E44)
    case "htop", "btop", "top": return ProgramLook(name: own, glyph: "≋", background: 0xFF8B1A1A)
    case "ssh": return ProgramLook(name: "SSH", glyph: "⇄", background: 0xFF5C6370)
    default: return ProgramLook(name: own.isEmpty ? "Terminal" : own, glyph: ">_", background: 0xFF2B2D33, foreground: 0xFF7EE787)
    }
}

/// The program's title if it set one, else the terminal's label, else the program's name.
public func terminalTitle(_ terminal: RexTerminal) -> String {
    let title = withoutStatusSymbol(terminal.title)
    return [title, terminal.label].first { !$0.isEmpty } ?? programLook(terminal).name
}

/// Without the sign an agent puts before its title to show that it works or waits, such as "✳ " or a spinner.
private func withoutStatusSymbol(_ title: String) -> String {
    guard let first = title.first?.unicodeScalars.first, title.dropFirst().first == " " else { return title }
    let category = first.properties.generalCategory
    let isSymbol = category == .otherSymbol || (category == .mathSymbol && first != "~") || "*·•".unicodeScalars.contains(first)
    return isSymbol ? String(title.dropFirst(2)) : title
}

/// The directory, short: the home folder as "~". Empty if unknown.
public func terminalPlace(_ terminal: RexTerminal) -> String {
    let directory = terminal.directory
    let parts = directory.split(separator: "/", omittingEmptySubsequences: false)
    guard parts.count >= 3, parts[0].isEmpty, parts[1] == "Users" || parts[1] == "home", !parts[2].isEmpty else { return directory }
    return (["~"] + parts.dropFirst(3)).joined(separator: "/")
}

/// "Blocked", "Working", "Done", "Error", or empty when idle or nothing is reported: for a small badge.
public func statusWord(_ terminal: RexTerminal) -> String {
    switch terminal.status?.state {
    case .blocked: "Blocked"
    case .working: "Working"
    case .done: "Done"
    case .error: "Error"
    case .idle, nil: ""
    }
}
