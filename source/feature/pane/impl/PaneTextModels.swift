import CorePresenter
import DataRexApi

/// How the text is read: with the terminal's line breaks, or with the lines it wrapped joined.
public enum TextMode: String, Hashable, Sendable, Codable { case screen, unwrapped }

public struct PaneTextState: UiState {
    public var mode = TextMode.unwrapped
    /// The text for `mode`; nil while it is read.
    public var text: String?
    /// The links and paths in it, the newest first.
    public var links: [String] = []
    public var showsLinks = false
    /// Why there is no text.
    public var problem = ""

    public init(mode: TextMode = .unwrapped, text: String? = nil, links: [String] = [], showsLinks: Bool = false, problem: String = "") {
        self.mode = mode
        self.text = text
        self.links = links
        self.showsLinks = showsLinks
        self.problem = problem
    }
}

public enum PaneTextEvent: UiEvent {
    case modeClicked(TextMode)
    case copyAllClicked
    case linksClicked, linksDismissed
    case linkClicked(String)
    case backClicked
}

/// The text in pieces of `lines` lines, each drawn as one text. A selection over several of them is joined with the line break between.
public func textBlocks(_ text: String, lines: Int = 100) -> [String] {
    let all = text.split(separator: "\n", omittingEmptySubsequences: false)
    return stride(from: 0, to: all.count, by: lines).map { all[$0 ..< min($0 + lines, all.count)].joined(separator: "\n") }
}
