import DataRexApi
import Foundation
import SwiftMultiplatform
import SwiftMultiplatformCupertino
import SwiftMultiplatformRuntime

/// The greys of the bars under and over the terminal.
public enum TerminalChrome {
    public static let bar = Color(0xFF1A1D23)
    public static let key = Color(0xFF2C313B)
    public static let field = Color(0xFF0E1116)
    public static let text = Color(0xFFE6E6E6)
    public static let secondary = Color(0xFFA9B0BC)
    public static let accent = Color(0xFF4C9BFF)
}

/// One key of the row and the tray: what it says, or a symbol.
public struct KeyCap: Hashable {
    public var key: TerminalKey
    public var title: String
    public var symbol: String?

    public init(_ key: TerminalKey) {
        self.key = key
        symbol = nil
        if key.ctrl, case .character(let character) = key.key {
            title = "Ctrl-" + String(character).uppercased()
            return
        }
        title = key.label
        switch key.key {
        case .named(.enter): title = "Enter"
        case .named(.up): symbol = "arrow.up"
        case .named(.down): symbol = "arrow.down"
        case .named(.left): symbol = "arrow.left"
        case .named(.right): symbol = "arrow.right"
        case .named(.backspace): symbol = "delete.left"
        default: break
        }
    }
}

/// The order of the row that is always there: what answers an agent first.
public func keyRowOrder(_ keys: [TerminalKey]) -> [TerminalKey] {
    let first = [
        TerminalKey(.escape), TerminalKey(.tab), TerminalKey("c"), TerminalKey("d"),
        TerminalKey(.left), TerminalKey(.down), TerminalKey(.up),
        TerminalKey(.right), TerminalKey(.enter)
    ]
    return first.filter(keys.contains) + keys.filter { !first.contains($0) }
}

/// Rows of the open tray, five places each, with the arrows as an upside-down T. A nil is an empty place.
public func keyTrayRows(_ keys: [TerminalKey]) -> [[TerminalKey?]] {
    let layout: [[TerminalKey]] = [
        [
            TerminalKey(.escape), TerminalKey(.tab), TerminalKey(.tab, shift: true),
            TerminalKey(.pageUp), TerminalKey(.pageDown)
        ],
        [
            TerminalKey("c"), TerminalKey("d"), TerminalKey(.backspace), TerminalKey(.up),
            TerminalKey("r")
        ],
        [TerminalKey(.enter), TerminalKey(.left), TerminalKey(.down), TerminalKey(.right)]
    ]
    var rows: [[TerminalKey?]] = layout.map { row in row.map { keys.contains($0) ? $0 : nil } }
    let rest = keys.filter { key in
        !layout
            .joined()
            .contains(key)
    }
    for start in stride(from: 0, to: rest.count, by: 5) {
        let slice = rest[start..<min(start + 5, rest.count)]
        rows.append(slice.map { $0 } + Array(repeating: nil, count: 5 - slice.count))
    }
    return rows
}

/// A rounded key cap. `modifier` sizes it.
@Composable
public func KeyCapButton(_ cap: KeyCap, modifier: Modifier = .empty, onClick: @escaping () -> Void)
{
    let shape = Shape.continuous(10)
    Box(
        modifier
            .height(44)
            .clip(shape)
            .background(TerminalChrome.key, shape: shape)
            .clickable(role: .button, onClick),
        contentAlignment: .center
    ) {
        if let symbol = cap.symbol {
            Icon(
                systemName: symbol,
                contentDescription: cap.title,
                pointSize: 17,
                weight: .semibold,
                tint: TerminalChrome.text
            )
        } else {
            Text(
                cap.title,
                modifier: Modifier.empty.padding(horizontal: 10),
                size: 15,
                fontWeight: .medium,
                color: TerminalChrome.text,
                softWrap: false,
                maxLines: 1
            )
        }
    }
}

/// One sideways-scrolling row of keys.
@Composable
public func KeyRow(
    _ keys: [TerminalKey],
    modifier: Modifier = .empty,
    onKey: @escaping (TerminalKey) -> Void
) {
    Row(
        modifier
            .fillMaxWidth()
            .horizontalScroll(rememberScrollState())
            .padding(horizontal: 10),
        horizontalArrangement: .spacedBy(6)
    ) {
        for terminalKey in keyRowOrder(keys) {
            key(terminalKey) {
                KeyCapButton(KeyCap(terminalKey), modifier: Modifier.empty.widthIn(min: 46)) {
                    onKey(terminalKey)
                }
            }
        }
    }
}

/// Every key, as a grid.
@Composable
public func KeysTray(
    _ keys: [TerminalKey],
    modifier: Modifier = .empty,
    onKey: @escaping (TerminalKey) -> Void
) {
    Column(
        modifier
            .fillMaxWidth()
            .padding(horizontal: 10),
        verticalArrangement: .spacedBy(6)
    ) {
        for (index, row) in keyTrayRows(keys).enumerated() {
            key(index) { KeyTrayRow(row, onKey: onKey) }
        }
    }
}

@Composable
private func KeyTrayRow(_ row: [TerminalKey?], onKey: @escaping (TerminalKey) -> Void) {
    Row(Modifier.empty.fillMaxWidth(), horizontalArrangement: .spacedBy(6)) {
        for (index, terminalKey) in row.enumerated() {
            key(index) {
                // The bottom row has four places for five columns: Enter takes two.
                let wide: CGFloat = row.count == 4 && index == 0 ? 2.12 : 1
                if let terminalKey {
                    KeyCapButton(KeyCap(terminalKey), modifier: Modifier.empty.weight(wide)) {
                        onKey(terminalKey)
                    }
                } else {
                    Spacer(Modifier.empty.weight(wide))
                }
            }
        }
    }
}

/// A heading and its ready-made replies, two beside each other.
@Composable
public func QuickReplies(
    _ title: String,
    _ replies: [String],
    modifier: Modifier = .empty,
    onReply: @escaping (String) -> Void
) {
    Column(
        modifier
            .fillMaxWidth()
            .padding(horizontal: 10),
        verticalArrangement: .spacedBy(8)
    ) {
        Text(
            title.uppercased(),
            size: 12,
            fontWeight: .semiBold,
            color: TerminalChrome.secondary,
            letterSpacing: .sp(0.6)
        )
        for start in stride(from: 0, to: replies.count, by: 2) {
            key(start) {
                Row(Modifier.empty.fillMaxWidth(), horizontalArrangement: .spacedBy(8)) {
                    for index in start..<(start + 2) {
                        key(index) {
                            if index < replies.count {
                                OutlineButton(replies[index], modifier: Modifier.empty.weight(1)) {
                                    onReply(replies[index])
                                }
                            } else {
                                Spacer(Modifier.empty.weight(1))
                            }
                        }
                    }
                }
            }
        }
    }
}

@Composable
public func OutlineButton(
    _ title: String,
    modifier: Modifier = .empty,
    onClick: @escaping () -> Void
) {
    let shape = Shape.continuous(10)
    Box(
        modifier
            .height(44)
            .clip(shape)
            .border(1, Color(0xFF3D4452), shape: shape)
            .clickable(role: .button, onClick),
        contentAlignment: .center
    ) {
        Text(
            title,
            size: 16,
            color: TerminalChrome.text,
            overflow: .ellipsis,
            softWrap: false,
            maxLines: 1
        )
    }
}

/// "Keys" or "Quick", highlighted while its tray is open.
@Composable
public func TrayToggle(
    _ title: String,
    systemImage: String,
    isOn: Bool,
    modifier: Modifier = .empty,
    padding: CGFloat = 14,
    onClick: @escaping () -> Void
) {
    let shape = Shape.continuous(10)
    let tint = isOn ? TerminalChrome.accent : TerminalChrome.secondary
    Row(
        modifier
            .height(40)
            .clip(shape)
            .background(isOn ? Color(0xFF1D3353) : .transparent, shape: shape)
            .clickable(role: .button, onClick)
            .padding(horizontal: padding),
        horizontalArrangement: .spacedBy(6),
        verticalAlignment: .center
    ) {
        Icon(
            systemName: systemImage,
            contentDescription: nil,
            pointSize: 16,
            weight: .medium,
            tint: tint
        )
        Text(title, size: 15, fontWeight: .semiBold, color: tint, softWrap: false, maxLines: 1)
    }
}

/// The reply's field, up to five lines, and the round send button. On the Mac Return sends and Shift-Return starts a new line.
/// `height` is the least the field and the button are.
@Composable
public func ReplyBar(
    _ draft: String,
    isSending: Bool,
    isEnabled: Bool,
    modifier: Modifier = .empty,
    height: CGFloat = 44,
    onChange: @escaping (String) -> Void,
    onSend: @escaping () -> Void
) {
    Row(
        modifier
            .fillMaxWidth()
            .padding(horizontal: 10),
        horizontalArrangement: .spacedBy(8),
        verticalAlignment: .bottom
    ) {
        let shape = Shape.continuous(12)
        Box(
            Modifier.empty
                .weight(1)
                .heightIn(min: height)
                .background(TerminalChrome.field, shape: shape)
                .border(1, Color(0xFF3D4452), shape: shape)
                .padding(horizontal: 12, vertical: (height - 22) / 2),
            contentAlignment: .centerStart
        ) {
            if draft.isEmpty {
                Text(
                    "Type a reply…",
                    size: 16,
                    color: TerminalChrome.secondary,
                    softWrap: false,
                    maxLines: 1
                )
            }
            BasicTextField(
                value: draft,
                onValueChange: onChange,
                modifier: Modifier.empty
                    .fillMaxWidth()
                    .onPreviewKeyEvent { sendsOnReturn($0, isEnabled && !isSending, onSend) },
                textStyle: TextStyle(color: TerminalChrome.text, fontSize: .sp(16)),
                maxLines: 5,
                cursorBrush: .solid(TerminalChrome.accent)
            )
        }
        SendButton(isSending: isSending, isEnabled: isEnabled, size: height, onClick: onSend)
    }
}

/// A plain Return on a Mac sends; it is taken also while a reply is on its way, so that it doesn't end up in the text.
private func sendsOnReturn(_ event: KeyEvent, _ canSend: Bool, _ onSend: () -> Void) -> Bool {
    #if targetEnvironment(macCatalyst)
        guard event.key == Key.Enter, !event.isShiftPressed, event.type == .keyDown else {
            return false
        }
        if canSend { onSend() }
        return true
    #else
        return false
    #endif
}

@Composable
private func SendButton(
    isSending: Bool,
    isEnabled: Bool,
    size: CGFloat,
    onClick: @escaping () -> Void
) {
    Box(
        Modifier.empty
            .size(size)
            .clip(.circle)
            .background(isEnabled ? TerminalChrome.text : TerminalChrome.key, shape: .circle)
            .clickable(enabled: isEnabled && !isSending, role: .button, onClick),
        contentAlignment: .center
    ) {
        if isSending {
            ProgressView(tint: Color(0xFF1A1D23))
        } else {
            Icon(
                systemName: "paperplane.fill",
                contentDescription: "Send",
                pointSize: 18,
                weight: .semibold,
                tint: isEnabled ? Color(0xFF12151B) : TerminalChrome.secondary
            )
        }
    }
}

/// A program's question above the bottom bar: a heading, the question, and a row for each answer. A long one scrolls.
@Composable
public func PromptCard(
    _ heading: String,
    question: String,
    options: [PromptChoice],
    modifier: Modifier = .empty,
    context: [String] = [],
    onSelect: @escaping (Int) -> Void
) {
    let shape = Shape.continuous(16)
    Column(
        modifier
            .fillMaxWidth()
            .padding(horizontal: 10, vertical: 8)
            .clip(shape)
            .background(TerminalChrome.bar, shape: shape)
            .border(1, Color(0xFF3D4452), shape: shape)
            .heightIn(max: 320)
            .verticalScroll(rememberScrollState())
            .padding(12),
        verticalArrangement: .spacedBy(8)
    ) {
        Text(
            heading,
            size: 12,
            fontWeight: .semiBold,
            color: TerminalChrome.secondary,
            letterSpacing: .sp(0.6)
        )
        if !context.isEmpty {
            Text(
                textPresentation(context.joined(separator: "\n")),
                size: 12,
                fontDesign: .monospaced,
                color: TerminalChrome.secondary,
                lineHeight: .sp(16)
            )
        }
        if !question.isEmpty {
            Text(textPresentation(question), size: 16, fontWeight: .semiBold, color: .white)
        }
        for option in options {
            key(option.number) { PromptOptionRow(option) { onSelect(option.number) } }
        }
    }
}

public struct PromptChoice: Hashable {
    public var number: Int
    public var text: String
    public var isPointed: Bool
    /// What the program wrote under the answer to explain it.
    public var detail: String

    public init(number: Int, text: String, detail: String = "", isPointed: Bool) {
        self.number = number
        self.text = text
        self.detail = detail
        self.isPointed = isPointed
    }
}

@Composable
private func PromptOptionRow(_ option: PromptChoice, onClick: @escaping () -> Void) {
    let shape = Shape.continuous(10)
    Row(
        Modifier.empty
            .fillMaxWidth()
            .heightIn(min: 46)
            .clip(shape)
            .background(TerminalChrome.key, shape: shape)
            .border(
                option.isPointed ? 2 : 0,
                option.isPointed ? TerminalChrome.accent : .transparent,
                shape: shape
            )
            .clickable(role: .button, onClick)
            .padding(horizontal: 10, vertical: 8),
        horizontalArrangement: .spacedBy(12),
        verticalAlignment: .center
    ) {
        Box(
            Modifier.empty
                .size(28)
                .background(TerminalChrome.field, shape: .continuous(6)),
            contentAlignment: .center
        ) {
            Text(
                "\(option.number)",
                size: 15,
                fontWeight: .semiBold,
                fontDesign: .monospaced,
                color: TerminalChrome.text
            )
        }
        Column(Modifier.empty.weight(1), verticalArrangement: .spacedBy(2)) {
            Text(textPresentation(option.text), size: 16, color: .white)
            if !option.detail.isEmpty {
                Text(textPresentation(option.detail), size: 13, color: TerminalChrome.secondary)
            }
        }
    }
}
