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
    }
    public var question: String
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
        var options: [Option] = [], index = last
        while index >= lines.startIndex {
            if let option = Self.option(lines[index]) {
                options.insert(option, at: 0)
                if option.number == 1 { break }
            } else if lines[index].allSatisfy(\.isWhitespace) || options.isEmpty {
                return nil
            }           // else the rest of a long answer, on the line after it
            index -= 1
        }
        guard options.count >= 2, options.map(\.number) == Array(1...options.count), options.contains(where: \.isPointed) else { return nil }
        // Nothing but hints below it: a program that went on is past its question.
        guard lines[(last + 1)...].filter({ !$0.allSatisfy(\.isWhitespace) }).count <= 3 else { return nil }
        self.options = options
        above = Array(lines[..<index].map { $0.trimmed }.filter { !$0.isEmpty }.suffix(8))
        question = lines[..<index].last { !$0.allSatisfy(\.isWhitespace) && !$0.allSatisfy { "─━-═╌".contains($0) || $0.isWhitespace } }.map { $0.trimmed } ?? ""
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
