/// The web addresses and the absolute paths (`/…`, `~/…`) in `text`, the one that stands last first, each once, at most `limit`.
/// A space ends one unless a backslash stands before it.
public func findLinks(in text: String, limit: Int = 30) -> [String] {
    var found: [String] = []
    for word in linkWords(text) {
        if let link = webAddress(in: word) ?? absolutePath(in: word) { found.append(link) }
    }
    var seen: Set<String> = []
    return Array(found.reversed().filter { seen.insert($0).inserted }.prefix(limit))
}

/// What could hold a link: the pieces between spaces, quotes, angle brackets and the lines of drawn boxes.
private func linkWords(_ text: String) -> [String] {
    var words: [String] = [], word = "", escaped = false
    for character in text {
        let isBox = character.unicodeScalars.first.map { (0x2500 ... 0x259F).contains($0.value) } ?? false
        let ends = character.isNewline || (character.isWhitespace && !escaped) || "\"'`<>|".contains(character) || isBox
        if ends {
            if !word.isEmpty { words.append(word) }
            word = ""
        } else {
            word.append(character)
        }
        escaped = character == "\\" && !escaped
    }
    if !word.isEmpty { words.append(word) }
    return words
}

private func webAddress(in word: String) -> String? {
    let low = word.lowercased()
    guard let start = [low.range(of: "https://"), low.range(of: "http://")].compactMap({ $0?.lowerBound }).min() else { return nil }
    let address = trimmedEnd(String(word[word.index(word.startIndex, offsetBy: low.distance(from: low.startIndex, to: start))...]))
    guard let slashes = address.range(of: "//"), address[slashes.upperBound...].contains(where: { $0.isLetter || $0.isNumber || $0 == "[" }) else { return nil }
    return address
}

/// A path starts the word, or follows a sign such as `=` or `(`; a slash inside a word belongs to a relative path.
private func absolutePath(in word: String) -> String? {
    var before: Character?
    for index in word.indices {
        let rest = word[index...]
        if rest.hasPrefix("/") || rest.hasPrefix("~/"), before.map({ "([{=:,".contains($0) }) ?? true {
            guard !rest.hasPrefix("//") else { return nil }
            let path = trimmedEnd(String(rest))
            return path.drop { $0 == "~" || $0 == "/" }.contains { $0.isLetter || $0.isNumber } ? path : nil
        }
        before = word[index]
    }
    return nil
}

/// Without the punctuation that ends a sentence, and without closing brackets that weren't opened.
private func trimmedEnd(_ text: String) -> String {
    var text = text
    while let last = text.last {
        if ".,;:!?*…".contains(last) { text.removeLast() }
        else if let open = [")": "(", "]": "[", "}": "{"][String(last)], text.filter({ String($0) == open }).count < text.filter({ $0 == last }).count {
            text.removeLast()
        } else {
            break
        }
    }
    return text
}
