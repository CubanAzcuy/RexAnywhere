/// A question a program asks with numbered answers, found in what its terminal shows:
///
///      Do you want to proceed?
///      ❯ 1. Yes
///        2. Yes, and don't ask again this session
///        3. No, and tell Claude what to do differently
///
/// Agents draw their questions this way, so each answer can be a button. The digit answers it.
public struct Prompt: Hashable, Sendable {
    public struct Option: Hashable, Sendable {
        /// The digit to press.
        public var number: Int
        public var text: String
        /// Where the program's own pointer stands.
        public var isPointed: Bool
        /// What the program wrote under the answer to explain it.
        public var detail: String = ""
        /// What to type to give this answer; nothing means its digit.
        public var keys: String = ""
        /// The letter of a yes-or-no answer typed as one letter and Enter.
        public var answerLetter: String? { keys.count == 2 && keys.first?.isLetter == true && keys.last == "\r" ? String(keys.prefix(1)) : nil }
        /// What the terminal gets when this answer is chosen.
        public var typed: String { keys.isEmpty ? String(number) : keys }
    }
    /// The whole question, its wrapped lines joined.
    public var question: String
    /// What the question is about, written above it: the command a permission is asked for, the heading of an asking.
    public var context: [String] = []
    public var options: [Option]
    /// The lines just above the answers, the question among them: what tells one asking from another with the same words.
    public var above: [String] = []

    /// The same asking, wherever the program's pointer stands by now.
    public func isSameAsking(as other: Prompt) -> Bool {
        question == other.question && above == other.above && options.map(\.text) == other.options.map(\.text)
    }

    /// The question at the end of `screen`, if what is there is one. A list without a pointer is only a list, so it gives nil.
    public init?(in screen: String) {
        let lines = screen.split(separator: "\n", omittingEmptySubsequences: false).suffix(60).map { Self.withoutFrame($0) }
        if let numbered = Prompt(numberedIn: lines) { self = numbered }
        else if let menu = Self.menu(in: lines) { self = menu }
        else if let yesNo = Self.yesNo(in: lines) { self = yesNo }
        else { return nil }
    }

    private init(question: String, context: [String], options: [Option], above: [String]) {
        self.question = question
        self.context = context
        self.options = options
        self.above = above
    }

    /// A menu without numbers, which the arrow keys move in and Enter chooses:
    ///
    ///      Trust this folder?
    ///
    ///      ❯ No, exit
    ///        Yes, I trust this folder
    ///
    ///      enter to confirm · esc to cancel
    ///
    /// Only with such a line of hints under it: a shell's own prompt sign with output above it looks the same otherwise.
    private static func menu(in lines: [String]) -> Prompt? {
        guard let pointed = lines.lastIndex(where: { isPointedAnswer($0) }) else { return nil }
        var first = pointed, last = pointed
        while first > lines.startIndex, isPlainAnswer(lines[first - 1]) { first -= 1 }
        while last < lines.endIndex - 1, isPlainAnswer(lines[last + 1]) { last += 1 }
        let below = lines[(last + 1)...].filter { !isBlank($0) }
        guard (2...8).contains(last - first + 1), below.count <= 3, below.contains(where: { isHint($0) }) else { return nil }
        guard first > lines.startIndex, isBlank(lines[first - 1]) || isRule(lines[first - 1]) else { return nil }
        let options = (first...last).map { index in
            let steps = index - pointed
            let arrows = String(repeating: steps < 0 ? "\u{1B}[A" : "\u{1B}[B", count: abs(steps))
            return Option(number: index - first + 1, text: index == pointed ? String(lines[index].trimmed.dropFirst()).trimmed : lines[index].trimmed,
                          isPointed: index == pointed, keys: arrows + "\r")
        }
        let asked = asked(above: Array(lines[..<first]))
        return Prompt(question: asked.question, context: asked.context, options: options,
                      above: Array(lines[..<first].map { $0.trimmed }.filter { !$0.isEmpty }.suffix(8)))
    }

    /// `❯ No, exit`: the pointer, a space, words that aren't a numbered answer.
    private static func isPointedAnswer(_ line: String) -> Bool {
        let text = line.trimmed
        guard let first = text.first, pointers.contains(first), text.dropFirst().first == " " else { return false }
        let words = String(text.dropFirst()).trimmed
        return !words.isEmpty && words.count <= 70 && option(words) == nil
    }

    private static func isPlainAnswer(_ line: String) -> Bool {
        let text = line.trimmed
        guard let first = text.first, !pointers.contains(first), !isRule(line), !isHint(line) else { return false }
        return text.count <= 70
    }

    /// `enter to confirm · esc to cancel`.
    private static func isHint(_ line: String) -> Bool {
        let text = line.lowercased()
        return ["enter to ", "esc to ", "to navigate", "to select"].contains { text.has($0) }
    }

    /// Whether `screen` still ends with a yes-or-no question and `letter` typed after it: the program waits for Enter.
    public static func awaitsEnter(after letter: String, in screen: String) -> Bool {
        guard let line = screen.split(separator: "\n").map({ withoutFrame($0).trimmed }).last(where: { !$0.isEmpty }),
              line.hasSuffix(letter) else { return false }
        var text = String(line.dropLast(letter.count))
        while let end = text.last, end == ":" || end == "?" || end == " " { text.removeLast() }
        return ["[y/n]", "(y/n)"].contains { text.lowercased().hasSuffix($0) }
    }

    /// `Overwrite the file? [y/N]` on the last line, where the program waits for a typed answer.
    private static func yesNo(in lines: [String]) -> Prompt? {
        guard let last = lines.lastIndex(where: { !isBlank($0) }) else { return nil }
        var text = lines[last].trimmed
        while let end = text.last, end == ":" || end == "?" || end == " " { text.removeLast() }
        let forms: [(String, String, String, Bool)] = [("[y/n]", "y", "n", false), ("(y/n)", "y", "n", false), ("[yes/no]", "yes", "no", false), ("(yes/no)", "yes", "no", false)]
        guard let form = forms.first(where: { text.lowercased().hasSuffix($0.0) }) else { return nil }
        let written = String(text.suffix(form.0.count))
        let question = String(text.dropLast(form.0.count)).trimmed
        guard !question.isEmpty else { return nil }
        let options = [Option(number: 1, text: "Yes", isPointed: written.contains(Character("Y")), keys: form.1 + "\r"),
                       Option(number: 2, text: "No", isPointed: written.contains(Character("N")) || !written.contains(Character("Y")), keys: form.2 + "\r")]
        return Prompt(question: question, context: [], options: options,
                      above: Array(lines[...last].map { $0.trimmed }.filter { !$0.isEmpty }.suffix(8)))
    }

    private init?(numberedIn lines: [String]) {
        guard let last = lines.lastIndex(where: { Self.option($0) != nil }) else { return nil }
        // Upwards from the last answer, over lines that continue one, to answer 1.
        var options: [Option] = [], index = last, below = ""
        while index >= lines.startIndex {
            if var option = Self.option(lines[index]) {
                option.detail = below
                below = ""
                options.insert(option, at: 0)
                if option.number == 1 { break }
            } else if lines[index].allSatisfy(\.isWhitespace) || options.isEmpty {
                return nil
            } else if !Self.isRule(lines[index]), below.count < 300 {
                // What explains the answer above it, or the rest of a long answer, on the line after it.
                below = below.isEmpty ? lines[index].trimmed : lines[index].trimmed + " " + below
            }
            index -= 1
        }
        guard options.count >= 2, options.map(\.number) == Array(1...options.count), options.contains(where: \.isPointed) else { return nil }
        // Nothing but hints below it: a program that went on is past its question.
        guard lines[(last + 1)...].filter({ !$0.allSatisfy(\.isWhitespace) }).count <= 3 else { return nil }
        self.options = options
        above = Array(lines[..<index].map { $0.trimmed }.filter { !$0.isEmpty }.suffix(8))
        let asked = Self.asked(above: Array(lines[..<index]))
        question = asked.question
        context = asked.context
    }

    /// The question with what it is about, as one text: for a card that has one place for both.
    public var questionWithContext: String {
        context.isEmpty ? question : context.joined(separator: "\n") + "\n\n" + question
    }

    /// The question is the lines that stand together right above the answers (a long one is wrapped); what stands above those, up to the
    /// line the program drew over its asking, is what the question is about.
    private static func asked(above lines: [String]) -> (question: String, context: [String]) {
        var index = lines.count - 1, question: [String] = [], context: [String] = []
        while index >= 0, isBlank(lines[index]) || isRule(lines[index]) { index -= 1 }
        while index >= 0, !isBlank(lines[index]), !isRule(lines[index]), question.count < 8 {
            question.insert(lines[index].trimmed, at: 0)
            index -= 1
        }
        while index >= 0, !isRule(lines[index]), context.count < 8 {
            if !isBlank(lines[index]) { context.insert(lines[index].trimmed, at: 0) }
            index -= 1
        }
        // Without a line drawn over it, what stands above is the talk before the question, not a part of it.
        return (question.joined(separator: " "), index >= 0 ? context : [])
    }

    private static func isBlank(_ line: String) -> Bool { line.allSatisfy(\.isWhitespace) }

    /// A line the program drew across: `────`, or the top of a box.
    private static func isRule(_ line: String) -> Bool {
        !isBlank(line) && line.allSatisfy { "─━-═╌╭╮╰╯┌┐└┘".contains($0) || $0.isWhitespace }
    }

    private static let pointers: Set<Character> = ["❯", "›", ">", "▶", "→", "●"]

    /// `❯ 2. Yes` or `  2) Yes`.
    private static func option(_ line: String) -> Option? {
        var rest = Substring(line.trimmed)
        let isPointed = rest.first.map(pointers.contains) ?? false
        if isPointed { rest = Substring(String(rest.dropFirst()).trimmed) }
        let digits = rest.prefix { $0.isASCII && $0.isNumber }
        guard let number = Int(digits), (1...9).contains(number) else { return nil }
        rest = rest.dropFirst(digits.count)
        guard rest.first == "." || rest.first == ")", rest.dropFirst().first == " " else { return nil }
        let text = String(rest.dropFirst()).trimmed
        return text.isEmpty ? nil : Option(number: number, text: text, isPointed: isPointed, detail: "", keys: "")
    }

    /// Without the border of a box drawn around it.
    private static func withoutFrame(_ line: Substring) -> String {
        var text = Substring(String(line).trimmed)
        let borders: Set<Character> = ["│", "┃", "|", "║"]
        if let first = text.first, borders.contains(first) { text = text.dropFirst() }
        if let last = text.last, borders.contains(last) { text = text.dropLast() }
        return String(text)
    }
}

extension String {
    /// Whether `part` stands somewhere in it (the standard library alone has no such search).
    func has(_ part: String) -> Bool {
        let all = Array(self), wanted = Array(part)
        guard !wanted.isEmpty, all.count >= wanted.count else { return false }
        return (0...(all.count - wanted.count)).contains { Array(all[$0..<($0 + wanted.count)]) == wanted }
    }
    var trimmed: String {
        var text = Substring(self)
        while text.first?.isWhitespace == true { text = text.dropFirst() }
        while text.last?.isWhitespace == true { text = text.dropLast() }
        return String(text)
    }
}
