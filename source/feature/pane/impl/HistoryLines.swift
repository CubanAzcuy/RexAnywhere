import DataRexApi

// The terminal's history as one list, kept as pure data. A shell's earlier lines are in the server's text and are read in chunks by where
// they stand in it. A program on the alternate screen keeps its history itself: there the list is put together from one screen after the
// other, each found again in the one before. Where a screen cannot be placed, the list starts again from it: nothing is guessed.

/// The rows of a terminal that were seen, oldest first.
struct HistoryLines: Hashable {
    static let most = 5000
    /// What is kept while the reader is away from the end of the list.
    static let mostHeld = 4 * most

    /// A program's rows that never scroll, above and below the part that does.
    var header: [TerminalLine] = [], footer: [TerminalLine] = []
    /// The footer as it was when the program showed its newest text: what stands at the end of the list. Scrolled back, a program may
    /// write over its footer, or over a row that was text, such as a way back to the end.
    var endFooter: [TerminalLine] = []
    /// A program's screen as it was last read, to find the next one in.
    var screen: [TerminalLine] = []
    /// Rows a program keeps at the top while it is scrolled back, such as the question that is being answered: they stand over rows of
    /// the text, and so are not written over what is known.
    var sticky: [TerminalLine] = []
    /// What scrolls, oldest first. The list on the page is these and then the footer.
    var lines: [TerminalLine] = []
    /// Where in `lines` what the program shows begins, and how many rows of it that is.
    var top = 0, shown = 0
    /// The number of the first row: a row keeps its number while rows are put above it, or dropped from the start.
    var base = 0
    /// Counts the times the list was started again.
    var generation = 0
    /// Whether the header and footer were told apart from what scrolls, by a scroll towards older text.
    var knowsFrame = false
    /// A shell: how many bytes of the server's text come before `lines`.
    var start = 0
    /// A shell: there is nothing to fetch above, or no more is kept.
    var isFull = false
    /// The reader is away from the end of the list: no row is taken from above them, so the list may pass `most`.
    var isHeld = false
    var palette: TerminalPalette?

    var rows: TerminalScreen { TerminalScreen(lines: lines + endFooter, palette: palette) }
    /// How many lines there are below what the program shows.
    var linesBack: Int { max(0, lines.count - top - shown) }
    var isEmpty: Bool { lines.isEmpty && header.isEmpty && footer.isEmpty && endFooter.isEmpty }

    /// A list of just this screen.
    func restarted(_ screen: TerminalScreen) -> HistoryLines {
        var new = HistoryLines()
        new.lines = screen.lines
        new.screen = screen.lines
        new.shown = screen.lines.count
        new.start = screen.start
        new.palette = screen.palette
        new.isHeld = isHeld
        new.generation = isEmpty ? generation : generation + 1
        return new
    }

    /// The reader left the end of the list, or is back at it. Back there, what passed the cap meanwhile goes, the oldest first.
    func held(_ isHeld: Bool) -> HistoryLines {
        var new = self
        new.isHeld = isHeld
        return isHeld ? new : new.droppingOldest(lines.count - Self.most)
    }

    // MARK: - A shell

    /// The end of the server's text was read again. What was kept above it stays.
    func takingTail(_ screen: TerminalScreen) -> HistoryLines {
        // Both times the whole text: it is the list, whatever changed in it.
        if screen.start == 0, start == 0, !lines.isEmpty, Self.place(of: screen.lines.map(\.text), in: lines.map(\.text), near: top) == nil {
            var new = restarted(screen)
            new.generation = generation
            new.base = base
            return new
        }
        guard !lines.isEmpty, let place = Self.place(of: screen.lines.map(\.text), in: lines.map(\.text), near: top) else { return restarted(screen) }
        var new = self
        new.palette = screen.palette
        // A text that is read whole and begins above what is kept: it holds all of it.
        if place < 0 {
            new.lines = screen.lines
            new.base += place
            new.start = screen.start
        } else {
            new.lines = Array(lines[..<place]) + screen.lines
        }
        new.top = max(0, place)
        new.shown = screen.lines.count
        return new.trimmed()
    }

    /// A chunk that ends a little into what is kept was read: what stands above goes on top.
    func prepending(_ chunk: TerminalScreen) -> HistoryLines {
        var new = self
        let kept = lines.prefix(Self.keyLength).map(\.text), read = chunk.lines.map(\.text)
        // The last line of a chunk can be cut through.
        guard let at = Self.lastPlace(of: kept, in: Array(read.dropLast())) else {
            new.isFull = true
            return new
        }
        let room = max(0, Self.most - lines.count), added = min(at, room)
        new.lines = Array(chunk.lines[(at - added) ..< at]) + lines
        new.base -= added
        new.top += added
        new.start = chunk.start
        new.isFull = added < at || chunk.start == 0
        return new
    }

    // MARK: - A program that keeps its own history

    /// The program's screen was read. Nil when it cannot be placed. `isAtEnd`: the program shows its newest text, so that what stood below
    /// it in the list is gone.
    func taking(_ screen: TerminalScreen, isAtEnd: Bool) -> HistoryLines? {
        guard !isEmpty else { return restarted(screen) }
        let height = max(self.screen.count, screen.lines.count)
        let old = Self.padded(self.screen, height), new = Self.padded(screen.lines, height)
        var history = self
        history.palette = screen.palette
        history.screen = screen.lines
        if let move = Move(from: old.map(\.text), to: new.map(\.text)) {
            if move.by == 0 {
                let above = min(header.count, height), below = min(footer.count, height - above)
                return history.writing(new, above: above, below: below, at: top, isAtEnd: isAtEnd)
            }
            let above: Int, below: Int
            if knowsFrame {
                above = header.count
                below = move.by < 0 && isAtEnd ? min(footer.count, move.below) : footer.count
            } else {
                above = move.above
                below = move.below
            }
            guard above + below < height else { return nil }
            // What stayed at the very top while the rest moved.
            var stays = 0
            while stays < move.above, old[stays] == new[stays] { stays += 1 }
            if !isAtEnd, stays > 0, !new[0].runs.isEmpty { history.sticky = Array(new.prefix(stays)) }
            if move.by > 0 {
                // The first time back: what was taken for scrolling text and is in fact the footer leaves the list.
                if !knowsFrame {
                    let still = move.still > 0 && move.still < below ? move.still : below
                    history = history.holding(footer: still, of: old)
                    history.knowsFrame = true
                }
            }
            return history.writing(new, above: above, below: below, at: history.top + above - history.header.count - move.by, isAtEnd: isAtEnd)
        }
        // Not a step from the screen before: perhaps a jump to a place that was already seen.
        let below = min(footer.count, height - 1), above = min(header.count, height - 1 - below)
        let region = new[above ..< height - below].map(\.text)
        guard let at = Self.found(region, in: lines.map(\.text), near: top) else { return nil }
        return history.writing(new, above: above, below: below, at: at, isAtEnd: isAtEnd)
    }

    /// With the list ending in what the program shows, the footer is made `count` rows long, out of or into the list.
    private func holding(footer count: Int, of old: [TerminalLine]) -> HistoryLines {
        guard top + shown >= lines.count, count != footer.count else { return self }
        var new = self
        if count > footer.count {
            new.lines.removeLast(min(count - footer.count, lines.count))
        } else {
            let from = old.count - footer.count
            new.lines += old[from ..< from + (footer.count - count)]
        }
        new.footer = Array(old.suffix(count))
        new.endFooter = new.footer
        new.shown = max(0, new.lines.count - new.top)
        return new
    }

    /// The scrolling part of `screen` is put at `index` of the list; the newest read wins.
    private func writing(_ screen: [TerminalLine], above: Int, below: Int, at index: Int, isAtEnd: Bool) -> HistoryLines {
        var new = self
        var region = Array(screen[above ..< screen.count - below])
        var foot = Array(screen.suffix(below))
        // The server's text comes without the empty rows at its end; here they were only filled up to compare.
        if isAtEnd {
            while foot.last?.runs.isEmpty == true { foot.removeLast() }
            if foot.isEmpty { while region.last?.runs.isEmpty == true { region.removeLast() } }
        }
        new.header = Array(screen.prefix(above))
        new.footer = foot
        if isAtEnd { new.endFooter = foot }
        let added = max(0, -index), place = max(0, index)
        var lines = added > 0 ? Array(region.prefix(added)) + self.lines : self.lines
        // Rows kept at the top of a program that is scrolled back hide text; what is known of it stays.
        var hiding = 0
        while !isAtEnd, hiding < min(sticky.count, region.count), region[hiding] == sticky[hiding] { hiding += 1 }
        for row in 0 ..< hiding where row >= added && place + row < lines.count { region[row] = lines[place + row] }
        let end = place + region.count
        if isAtEnd || end > lines.count {
            lines = Array(lines.prefix(place)) + region
        } else {
            lines.replaceSubrange(place ..< end, with: region)
        }
        new.lines = lines
        new.base -= added
        new.top = place
        new.shown = region.count
        return new.trimmed()
    }

    /// Past the cap the oldest go; if the program is up there, the newest do. While the reader is away from the end nothing goes, up to
    /// `mostHeld`, past which the oldest do.
    private func trimmed() -> HistoryLines {
        if isHeld { return droppingOldest(lines.count - Self.mostHeld) }
        let over = lines.count - Self.most
        guard over > 0 else { return self }
        guard top < over else { return droppingOldest(over) }
        var new = self
        new.lines.removeLast(over)
        new.isFull = true
        return new
    }

    private func droppingOldest(_ count: Int) -> HistoryLines {
        guard count > 0 else { return self }
        var new = self
        new.lines.removeFirst(count)
        new.base += count
        new.top = max(0, top - count)
        new.isFull = true
        return new
    }

    private static func padded(_ lines: [TerminalLine], _ height: Int) -> [TerminalLine] {
        lines + Array(repeating: TerminalLine(), count: max(0, height - lines.count))
    }

    private static let keyLength = 40

    /// Where `new` begins in `old`, when its first lines are found there; negative when `old` begins inside `new`.
    static func place(of new: [String], in old: [String], near expected: Int) -> Int? {
        let key = Array(new.prefix(keyLength))
        var best: Int?
        for at in old.indices where agrees(key, old, from: at) {
            if best == nil || abs(at - expected) < abs(best! - expected) { best = at }
        }
        if let best { return best }
        let start = Array(old.prefix(keyLength))
        for at in new.indices.dropFirst() where agrees(start, new, from: at) { return -at }
        return nil
    }

    /// `key` stands in `lines` from `at` on, as far as both go, with enough in it to be sure.
    private static func agrees(_ key: [String], _ lines: [String], from at: Int) -> Bool {
        let count = min(key.count, lines.count - at)
        var telling = 0
        for offset in 0 ..< count {
            guard key[offset] == lines[at + offset] else { return false }
            if !isBlank(key[offset]) { telling += 1 }
        }
        return telling >= min(3, key.filter { !isBlank($0) }.count) && telling > 0
    }

    private static func lastPlace(of key: [String], in lines: [String]) -> Int? {
        lines.indices.reversed().first { agrees(key, lines, from: $0) }
    }

    /// Where `region` stands in `lines`, which it may overhang at the start or at the end: most of it has to agree in one piece.
    static func found(_ region: [String], in lines: [String], near expected: Int) -> Int? {
        let telling = region.filter { !isBlank($0) }.count
        let needed = max(min(5, telling), telling / 2)
        guard needed > 0 else { return nil }
        var best: (at: Int, score: Int)?
        for at in (1 - region.count) ..< max(1, lines.count) {
            var run = 0, score = 0
            for offset in region.indices where at + offset >= 0 && at + offset < lines.count {
                if region[offset] == lines[at + offset] {
                    if !isBlank(region[offset]) { run += 1 }
                    score = max(score, run)
                } else {
                    run = 0
                }
            }
            guard score >= needed else { continue }
            if best == nil || score > best!.score || score == best!.score && abs(at - expected) < abs(best!.at - expected) { best = (at, score) }
        }
        return best?.at
    }

    static func isBlank(_ text: String) -> Bool { text.allSatisfy(\.isWhitespace) }
}

/// How one screen became the next: the scrolling part moved by `by` rows, down towards older text when positive, not at all when zero.
struct Move: Hashable {
    var by: Int
    /// The rows above and below what scrolled.
    var above: Int, below: Int
    /// The rows at the end that are the same in both.
    var still: Int

    /// Nil when the second screen is not the first one moved, nor mostly the same.
    init?(from old: [String], to new: [String]) {
        let height = old.count
        guard height == new.count, height > 0 else { return nil }
        var still = 0
        while still < height, old[height - 1 - still] == new[height - 1 - still] { still += 1 }
        self.still = still
        var best: (by: Int, score: Int, first: Int, end: Int)?
        for distance in 1 ..< max(1, height - 2) {
            for by in [distance, -distance] {
                let found = Self.matches(old, new, by: by)
                guard found.score >= 3, found.score * 3 >= found.possible else { continue }
                if best == nil || found.score > best!.score { best = (by, found.score, found.first, found.end) }
            }
        }
        let telling = old.filter { !HistoryLines.isBlank($0) }.count
        let same = old.indices.filter { old[$0] == new[$0] && !HistoryLines.isBlank(old[$0]) }.count
        // Mostly the same in place, such as a spinner that turns: nothing moved.
        if let best, best.score > same || same * 2 < telling {
            by = best.by
            above = min(best.first, best.first + best.by)
            let end = min(best.end + best.by, height - still)
            below = max(0, height - (best.by > 0 ? end : best.end))
        } else if same * 2 >= telling, telling > 0 {
            by = 0
            above = 0
            below = 0
        } else {
            return nil
        }
    }

    /// The rows of `old` that stand `by` further down in `new`, in pieces of at least two that say something and did not just stay.
    /// `first` and `end` bound them, in `old`.
    private static func matches(_ old: [String], _ new: [String], by: Int) -> (score: Int, possible: Int, first: Int, end: Int) {
        let height = old.count, from = max(0, -by), to = min(height, height - by)
        var score = 0, possible = 0, first = height, end = 0
        var run = from, telling = 0
        for row in from ... to {
            if row < to, !HistoryLines.isBlank(old[row]) { possible += 1 }
            if row < to, old[row] == new[row + by] {
                if !HistoryLines.isBlank(old[row]) && old[row] != new[row] { telling += 1 }
            } else {
                if telling >= 2 {
                    score += telling
                    first = min(first, run)
                    end = max(end, row)
                }
                run = row + 1
                telling = 0
            }
        }
        return (score, possible, first, end)
    }
}

/// The way back to the newest text of a program that may be further back than was counted: after each turn of the wheel its screen is
/// read, and the wheel is turned on until two reads in a row show the same place.
struct LatestChase: Hashable {
    /// The notches of one turn, and the most that are sent in all; fewer when typing waits behind, so that a screen that never comes to
    /// rest does not hold it back long.
    static let batch = 500, most = 10_000, mostWhileInputWaits = 2_000

    private var screen: [String]
    /// The notches sent, those sent since the screen last moved, and the reads in a row that showed it where it was.
    private var sent: Int, idle: Int, unmoved = 0
    /// The program hears arrow keys, which first move its cursor to the bottom: it has moved them all only after a screenful.
    private var byArrows: Bool

    /// `first` notches are sent to a program that showed `before`.
    init(first: Int, before: TerminalScreen, byArrows: Bool) {
        screen = before.lines.map(\.text)
        sent = first
        idle = first
        self.byArrows = byArrows
    }

    /// What to turn the wheel by after this read: 0 to only look again, nil when that was all.
    mutating func next(_ read: TerminalScreen, isScrolledAgain: Bool, isInputWaiting: Bool) -> Int? {
        guard !isScrolledAgain else { return nil }
        let text = read.lines.map(\.text)
        let stayed = Self.isSamePlace(screen, text)
        screen = text
        if stayed {
            unmoved += 1
            if unmoved < 2 { return 0 }
            if !byArrows || idle > text.count { return nil }
        } else {
            idle = 0
        }
        unmoved = 0
        let more = min(Self.batch, (isInputWaiting ? Self.mostWhileInputWaits : Self.most) - sent)
        guard more > 0 else { return nil }
        sent += more
        idle += more
        return more
    }

    /// The same, or the same but for a row or two that change in place, such as a spinner or a ruler.
    private static func isSamePlace(_ old: [String], _ new: [String]) -> Bool {
        let both = min(old.count, new.count)
        return abs(old.count - new.count) + (0 ..< both).filter { old[$0] != new[$0] }.count <= 2
    }
}

/// The history of the terminal on a page, and what is being fetched for it.
struct Scrollback: Hashable {
    var history = HistoryLines()
    /// More of the history is on its way.
    var isLoading = false
    /// The program's history has no more above.
    var reachedStart = false
    /// Wheel notches to send the program now; taken by who sends them.
    var notches = 0
    /// The notches the last scroll had, and how many lines a notch has turned out to move.
    private(set) var sent = 0, linesPerNotch = 1.0
    /// Looks since the scroll that showed nothing new, and a screen that could not be placed.
    private var still = 0, unplaced: TerminalScreen?
    /// The program hears the wheel as arrow keys, which move its cursor to the top before the text moves; and how many were sent since it last did.
    private var byArrows = false, idle = 0
    private var screen = TerminalScreen.empty

    /// The first ask for more, before it is known how far a notch goes.
    static let firstNotches = 5

    /// How far back one scroll goes: well under a screen, so that the two screens have rows in common. Also over rows that are known
    /// already, after a jump to the end: a program may move further for many notches at once than for as many in turn.
    private var step: Int {
        guard sent > 0 else { return Self.firstNotches }
        let rows = Double(max(history.shown, 4)) * 0.6
        return min(30, max(1, Int(rows / max(linesPerNotch, 0.5))))
    }

    /// Another kind of screen, as when a program starts or ends: nothing is kept, and the list is a new one, so that where the reader was
    /// in the old list does not hold in it. Left away from the end, the top of a program's one screen would ask for more by itself.
    func startingOver() -> Scrollback {
        var new = Scrollback()
        new.history.generation = history.isEmpty ? history.generation : history.generation + 1
        return new
    }

    /// The reader is at the top of the list, and the program keeps the history.
    func asking(byArrows: Bool = false) -> Scrollback {
        var new = self
        new.notches = 0
        guard !isLoading, !reachedStart, !history.isEmpty, history.lines.count < HistoryLines.most else { return new }
        new.isLoading = true
        new.still = 0
        new.byArrows = byArrows
        new.notches = step
        new.sent = new.notches
        new.idle = new.notches
        return new
    }

    /// A program's screen was read, with no scroll left to go. `isAtEnd`: the program shows its newest text.
    func readingProgram(_ read: TerminalScreen, isAtEnd: Bool) -> Scrollback {
        var new = self
        new.notches = 0
        if read == screen, !isLoading, unplaced == nil { return new }
        guard let history = history.taking(read, isAtEnd: isAtEnd) else {
            // While scrolled back, a screen can be caught half drawn: it counts when it is read twice.
            if !isAtEnd, unplaced != read {
                new.unplaced = read
                return new
            }
            new.history = self.history.restarted(read)
            new.screen = read
            new.unplaced = nil
            new.isLoading = false
            new.reachedStart = false
            return new
        }
        let added = self.history.base - history.base, moved = history.top - self.history.top
        new.history = history
        new.screen = read
        new.unplaced = nil
        if isAtEnd { new.isLoading = false; new.reachedStart = false }
        guard new.isLoading else { return new }
        let isFurther = added > 0 || moved < 0
        if isFurther {
            let distance = Double(added - moved)
            // Some of a batch of arrows may only have moved the cursor: an arrow is a line.
            new.linesPerNotch = byArrows ? 1 : distance / Double(max(sent, 1))
            new.still = 0
            new.idle = 0
            // Back over rows that are kept already, after a jump to the end: on until there is something new.
            if added > 0 { new.isLoading = false }
            else {
                new.notches = new.step
                new.sent = new.notches
                new.idle = new.notches
            }
        } else {
            new.still += 1
            // The program takes a moment to draw: only the second look in which nothing moved says that nothing will.
            if new.still >= 2 {
                if byArrows, new.idle <= new.history.shown {
                    new.still = 0
                    new.notches = new.step
                    new.sent = new.notches
                    new.idle += new.notches
                } else {
                    new.isLoading = false
                    new.reachedStart = true
                }
            }
        }
        return new
    }

    /// The reader left the end of the list, or is back at it.
    func readerAway(_ isAway: Bool) -> Scrollback {
        var new = self
        new.history = history.held(isAway)
        return new
    }

    /// A shell's screen was read.
    func readingShell(_ read: TerminalScreen) -> Scrollback {
        guard read != screen else { return self }
        var new = self
        new.history = history.takingTail(read)
        new.screen = read
        if new.history.generation != history.generation { new.isLoading = false }
        return new
    }

    /// What was asked for above a shell's lines came.
    func prepending(_ chunk: TerminalScreen) -> Scrollback {
        var new = self
        new.history = history.prepending(chunk)
        new.isLoading = false
        return new
    }

    /// The program is sent to its newest text, or is about to get input, on which it goes there by itself.
    func ending() -> Scrollback {
        var new = self
        new.isLoading = false
        new.reachedStart = false
        new.notches = 0
        new.still = 0
        new.unplaced = nil
        return new
    }
}
