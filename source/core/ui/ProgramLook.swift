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

// What a terminal is called. A person names tabs, and sometimes a terminal; the program's title says what it is doing now.
// So a name that was given comes first, and the title then stands below it.

/// The name of the terminal's tab, else the terminal's own, else the program's title, else the program's name.
/// The terminals of a split tab share its name; what stands below tells them apart.
public func terminalTitle(_ terminal: RexTerminal) -> String {
    if let name = givenName(terminal) { return name }
    let title = withoutStatusSymbol(terminal.title)
    return title.isEmpty ? programLook(terminal).name : title
}

/// What to say below a name that was given: the program's title, else the terminal's own name below its tab's. Empty when the
/// row is named by the title or the program, and when there is nothing more to say: then the place is what there is to show.
public func terminalTask(_ terminal: RexTerminal) -> String {
    guard let name = givenName(terminal) else { return "" }
    let title = withoutStatusSymbol(terminal.title)
    let task = title.isEmpty ? blockName(terminal) ?? "" : title
    return task == name ? "" : task
}

private func givenName(_ terminal: RexTerminal) -> String? { tabName(terminal) ?? blockName(terminal) }

/// Nil for no label and for the one Rex gives a tab by itself, `Window` and eight hex digits.
private func tabName(_ terminal: RexTerminal) -> String? {
    let label = terminal.tabLabel
    let isRexOwn = label.range(of: "^Window [0-9a-f]{8}$", options: .regularExpression) != nil
    return label.isEmpty || isRexOwn ? nil : label
}

/// Nil for no label, for Rex's `shell`, and for one that only repeats the program's name.
private func blockName(_ terminal: RexTerminal) -> String? {
    let label = terminal.label
    var program = terminal.program.split(separator: "/").last ?? ""
    if program.hasPrefix("-") { program = program.dropFirst() }          // a login shell
    let isProgram = label == String(program) || label == programLook(terminal).name
    return label.isEmpty || label == "shell" || isProgram ? nil : label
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
