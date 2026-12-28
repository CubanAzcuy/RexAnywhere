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
        return text.isEmpty ? nil : Option(number: number, text: text, isPointed: isPointed)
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
    var trimmed: String {
        var text = Substring(self)
        while text.first?.isWhitespace == true { text = text.dropFirst() }
        while text.last?.isWhitespace == true { text = text.dropLast() }
        return String(text)
    }
}
