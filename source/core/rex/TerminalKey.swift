/// A key that isn't text, for a terminal: what a phone's keyboard lacks.
public struct TerminalKey: Hashable, Sendable, Codable {
    public enum Named: String, Hashable, Sendable, Codable, CaseIterable {
        case enter, escape, tab, backspace, delete, space, home, end, insert
        case up = "arrow_up", down = "arrow_down", left = "arrow_left", right = "arrow_right", pageUp = "page_up", pageDown = "page_down"
        case f1, f2, f3, f4, f5, f6, f7, f8, f9, f10, f11, f12
    }
    public enum Key: Hashable, Sendable, Codable {
        case named(Named)
        /// A letter or a digit, as in Ctrl-C.
        case character(Character)

        public init(from decoder: Decoder) throws {
            let text = try decoder.singleValueContainer().decode(String.self)
            self = Named(rawValue: text).map { .named($0) } ?? .character(text.first ?? " ")
        }

        public func encode(to encoder: Encoder) throws {
            var value = encoder.singleValueContainer()
            switch self {
            case .named(let named): try value.encode(named.rawValue)
            case .character(let character): try value.encode(String(character))
            }
        }
    }

    public var key: Key
    public var ctrl = false
    public var alt = false
    public var shift = false

    public init(_ key: Named, ctrl: Bool = false, alt: Bool = false, shift: Bool = false) {
        self.key = .named(key)
        self.ctrl = ctrl
        self.alt = alt
        self.shift = shift
    }

    /// Ctrl with a letter by default, as that is what such keys are for.
    public init(_ character: Character, ctrl: Bool = true, alt: Bool = false) {
        key = .character(character)
        self.ctrl = ctrl
        self.alt = alt
    }

    /// As people write it: `Esc`, `⇧Tab`, `^C`.
    public var label: String {
        let name: String
        switch key {
        case .named(.escape): name = "Esc"
        case .named(.enter): name = "⏎"
        case .named(.tab): name = "Tab"
        case .named(.backspace): name = "⌫"
        case .named(.delete): name = "Del"
        case .named(.space): name = "Space"
        case .named(.up): name = "↑"
        case .named(.down): name = "↓"
        case .named(.left): name = "←"
        case .named(.right): name = "→"
        case .named(.pageUp): name = "PgUp"
        case .named(.pageDown): name = "PgDn"
        case .named(let other): name = other.rawValue.prefix(1).uppercased() + other.rawValue.dropFirst()
        case .character(let character): name = String(character).uppercased()
        }
        return (ctrl ? "^" : "") + (alt ? "⌥" : "") + (shift ? "⇧" : "") + name
    }

    /// The key event `client.key` takes, or nil for a character Rex has no key for.
    public var event: JSONValue? {
        var code: String, text = "", codepoint = 0
        switch key {
        case .named(let named):
            code = named.rawValue
            switch named {
            case .enter: (text, codepoint) = ("\r", 13)
            case .tab: (text, codepoint) = (shift ? "" : "\t", 9)
            case .space: (text, codepoint) = (" ", 32)
            case .escape: codepoint = 27
            case .backspace: codepoint = 8
            default: break
            }
        case .character(let character):
            let lower = Character(character.lowercased())
            guard let ascii = lower.asciiValue else { return nil }
            switch lower {
            case "a"..."z": code = "key_\(lower)"
            case "0"..."9": code = "digit_\(lower)"
            default:
                let names: [Character: String] = ["`": "backquote", "\\": "backslash", "[": "bracket_left", "]": "bracket_right", ",": "comma", "=": "equal", "-": "minus", ".": "period",
                                                  "'": "quote", ";": "semicolon", "/": "slash"]
                guard let name = names[lower] else { return nil }
                code = name
            }
            codepoint = Int(ascii)
            text = ctrl || alt ? "" : String(lower)
        }
        let mods = [shift ? "shift" : nil, ctrl ? "ctrl" : nil, alt ? "alt" : nil].compactMap { $0 }.joined(separator: "+")
        return ["key": .string(code), "mods": .string(mods), "consumed_mods": "", "text": .string(ctrl || alt ? "" : text), "unshifted_codepoint": .number(Double(codepoint)),
                "composing": false, "action": "press"]
    }
}
