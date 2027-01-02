#if targetEnvironment(macCatalyst)
    import DataRexApi
    import Foundation
    import SwiftMultiplatform
    import SwiftMultiplatformCupertino
    import SwiftMultiplatformRuntime

    /// The colours of the Mac's window, sampled from Rex's own. The sidebar follows the appearance; the panel is the
    /// terminal's and always dark, with the server theme's ground and text when it says them.
    public struct MacColors {
        public var sidebarTop, sidebarBottom, selected, selectedEdge, hovered, heading, title,
            titleOn, place, symbol: Color

        public static let dark = MacColors(
            sidebarTop: Color(0xFF16162B),
            sidebarBottom: Color(0xFF141A2A),
            selected: Color(0xFF2D2D3D),
            selectedEdge: Color(0xFF454556),
            hovered: Color(0xFF232337),
            heading: Color(0xFF6F7584),
            title: Color(0xFF939CA8),
            titleOn: Color(0xFFC9D4DE),
            place: Color(0xFF616876),
            symbol: Color(0xFF959CA8)
        )
        public static let light = MacColors(
            sidebarTop: Color(0xFFECECF1),
            sidebarBottom: Color(0xFFE8EAF0),
            selected: Color(0x17000000),
            selectedEdge: Color(0x0F000000),
            hovered: Color(0x0C000000),
            heading: Color(0xFF80838D),
            title: Color(0xFF454852),
            titleOn: Color(0xFF14161B),
            place: Color(0xFF8B8F99),
            symbol: Color(0xFF5F636D)
        )
    }

    public enum MacPanel {
        public static let ground = Color(0xFF0E141B)
        public static let border = Color(0xFF262C36)
        public static let edge = Color(0xFF060B16)
        public static let text = Color(0xFFC9D4DE)
        public static let secondary = Color(0xFF939CA8)
        public static let dim = Color(0xFF6F7584)
        public static let control = Color(0xFF212833)
        /// The room around the panel, its corners, and the height of its title.
        /// Menlo at this size has Rex's cell: 7 points wide.
        public static let font = FontFamily(
            Font("Menlo-Regular"),
            Font("Menlo-Bold", weight: .bold),
            Font("Menlo-Italic", style: .italic),
            Font("Menlo-BoldItalic", weight: .bold, style: .italic)
        )
        public static let textSize: CGFloat = 11.6, lineHeight: CGFloat = 14
        public static let margin: CGFloat = 2.5, radius: CGFloat = 10, strip: CGFloat = 34
    }

    /// The height of the window's title bar with the empty toolbar, the row of the window's buttons.
    public let macTopStrip: CGFloat = 38

    /// Claude's orange as Rex draws it.
    private let macClaude: UInt32 = 0xFFE5693F

    /// A terminal's program as a small wide tile, with a dot when it is blocked, working or failed.
    @Composable
    public func MacBadge(
        _ terminal: RexTerminal,
        modifier: Modifier = .empty
    ) {
        let look = programLook(terminal)
        let isPrompt = look.glyph == ">_"
        let ground = isPrompt
            ? Color(0xFF2A2D31)
            : terminal.program
                .lowercased()
                .contains("claude") || look.glyph == "✳" ? Color(macClaude) : Color(look.background)
        let dot = statusColor(terminal), showsDot = macIsMarked(terminal)
        let shape = Shape.continuous(4.5)
        Box(
            modifier
                .width(20)
                .height(16),
            contentAlignment: .center
        ) {
            Box(
                Modifier.empty
                    .fillMaxSize()
                    .background(ground, shape: shape)
                    .border(0.5, Color(0x33FFFFFF), shape: shape),
                contentAlignment: .center
            ) {
                Text(
                    textPresentation(look.glyph),
                    size: isPrompt ? 8.5 : 11,
                    fontWeight: .bold,
                    fontDesign: isPrompt ? .monospaced : .default,
                    color: isPrompt ? Color(0xFF7EE08A) : Color(look.foreground),
                    softWrap: false,
                    maxLines: 1
                )
            }
            if showsDot {
                Box(
                    Modifier.empty
                        .align(.topEnd)
                        .offset(x: 2.5, y: -2.5)
                        .size(7)
                        .background(dot, shape: .circle)
                )
            }
        }
    }

    private func macIsMarked(_ terminal: RexTerminal) -> Bool {
        switch terminal.status?.state {
        case .blocked, .working, .error: true
        default: false
        }
    }

    /// A symbol to click, faintly marked under the pointer.
    @Composable
    public func MacIconButton(
        _ systemName: String,
        label: String,
        tint: Color,
        modifier: Modifier = .empty,
        size: CGFloat = 24,
        pointSize: CGFloat = 14,
        onClick: @escaping () -> Void
    ) {
        let source = remember { MutableInteractionSource() }
        let isHovered = source.collectIsHoveredAsState().value
        let shape = Shape.continuous(6)
        Box(
            modifier
                .size(size)
                .clip(shape)
                .background(isHovered ? tint.copy(alpha: 0.16) : .transparent, shape: shape)
                .hoverable(source)
                .help(label)
                .clickable(role: .button, onClick),
            contentAlignment: .center
        ) {
            Icon(
                systemName: systemName,
                contentDescription: label,
                pointSize: pointSize,
                weight: .regular,
                tint: tint
            )
        }
    }

    /// A small worded button of the panel, lit while what it opens is open.
    @Composable
    public func MacTextButton(
        _ title: String,
        modifier: Modifier = .empty,
        isOn: Bool = false,
        width: CGFloat? = nil,
        height: CGFloat = 22,
        ground: Color = .transparent,
        onClick: @escaping () -> Void
    ) {
        let source = remember { MutableInteractionSource() }
        let isHovered = source.collectIsHoveredAsState().value
        let shape = Shape.continuous(6)
        let sized = width.map { modifier.width($0) } ?? modifier
        Box(
            sized
                .height(height)
                .clip(shape)
                .background(
                    isOn ? Color(0xFF1D3353) : isHovered ? MacPanel.control : ground,
                    shape: shape
                )
                .hoverable(source)
                .clickable(role: .button, onClick)
                .padding(horizontal: width == nil ? 8 : 2),
            contentAlignment: .center
        ) {
            Text(
                title,
                size: 12,
                color: isOn ? Color(0xFF8ABDE4) : MacPanel.text,
                overflow: .ellipsis,
                softWrap: false,
                maxLines: 1
            )
        }
    }

    /// The keys as a small block, in the rows a keyboard has them.
    @Composable
    public func MacKeysTray(
        _ keys: [TerminalKey],
        modifier: Modifier = .empty,
        onKey: @escaping (TerminalKey) -> Void
    ) {
        Column(
            modifier.padding(horizontal: 10, vertical: 8),
            verticalArrangement: .spacedBy(4)
        ) {
            for (index, row) in keyTrayRows(keys).enumerated() {
                key(index) { MacKeyRow(row, onKey: onKey) }
            }
        }
    }

    @Composable
    private func MacKeyRow(_ row: [TerminalKey?], onKey: @escaping (TerminalKey) -> Void) {
        Row(horizontalArrangement: .spacedBy(4)) {
            for (index, terminalKey) in row.enumerated() {
                key(index) {
                    let width: CGFloat = row.count == 4 && index == 0 ? 132 : 64
                    if let terminalKey {
                        MacTextButton(
                            KeyCap(terminalKey).title,
                            width: width,
                            height: 26,
                            ground: MacPanel.control
                        ) { onKey(terminalKey) }
                    } else {
                        Spacer(Modifier.empty.width(width))
                    }
                }
            }
        }
    }

    /// Ready-made replies, a line for each group.
    @Composable
    public func MacQuickTray(
        _ groups: [(title: String, replies: [String])],
        modifier: Modifier = .empty,
        onReply: @escaping (String) -> Void
    ) {
        Column(
            modifier.padding(horizontal: 10, vertical: 8),
            verticalArrangement: .spacedBy(6)
        ) {
            for group in groups {
                key(group.title) { MacQuickRow(group.title, group.replies, onReply: onReply) }
            }
        }
    }

    @Composable
    private func MacQuickRow(
        _ title: String,
        _ replies: [String],
        onReply: @escaping (String) -> Void
    ) {
        Row(horizontalArrangement: .spacedBy(6), verticalAlignment: .center) {
            Text(
                title,
                modifier: Modifier.empty.width(64),
                size: 11,
                fontWeight: .semiBold,
                color: MacPanel.dim,
                softWrap: false,
                maxLines: 1
            )
            for reply in replies {
                key(reply) {
                    MacTextButton(reply, height: 24, ground: MacPanel.control) { onReply(reply) }
                }
            }
        }
    }

    /// A program's question with its answers, small, at the panel's lower left.
    @Composable
    public func MacPromptCard(
        _ heading: String,
        question: String,
        options: [PromptChoice],
        modifier: Modifier = .empty,
        context: [String] = [],
        onSelect: @escaping (Int) -> Void
    ) {
        let shape = Shape.continuous(10)
        Column(
            modifier
                .padding(horizontal: 10, vertical: 8)
                .widthIn(max: 520)
                .fillMaxWidth()
                .clip(shape)
                .background(Color(0xFF151C25), shape: shape)
                .border(1, MacPanel.border, shape: shape)
                .heightIn(max: 300)
                .verticalScroll(rememberScrollState())
                .padding(10),
            verticalArrangement: .spacedBy(5)
        ) {
            Text(
                heading,
                size: 11,
                fontWeight: .semiBold,
                color: MacPanel.dim,
                letterSpacing: .sp(0.5)
            )
            if !context.isEmpty {
                Text(
                    textPresentation(context.joined(separator: "\n")),
                    size: 11,
                    color: MacPanel.dim,
                    fontFamily: MacPanel.font,
                    lineHeight: .sp(14)
                )
            }
            if !question.isEmpty {
                Text(textPresentation(question), size: 13, fontWeight: .semiBold, color: .white)
            }
            for option in options {
                key(option.number) { MacPromptOption(option) { onSelect(option.number) } }
            }
        }
    }

    @Composable
    private func MacPromptOption(_ option: PromptChoice, onClick: @escaping () -> Void) {
        let source = remember { MutableInteractionSource() }
        let isHovered = source.collectIsHoveredAsState().value
        let shape = Shape.continuous(7)
        Row(
            Modifier.empty
                .fillMaxWidth()
                .heightIn(min: 30)
                .clip(shape)
                .background(isHovered ? Color(0xFF2C3542) : MacPanel.control, shape: shape)
                .border(
                    option.isPointed ? 1.5 : 0,
                    option.isPointed ? TerminalChrome.accent : .transparent,
                    shape: shape
                )
                .hoverable(source)
                .clickable(role: .button, onClick)
                .padding(horizontal: 8, vertical: 4),
            horizontalArrangement: .spacedBy(10),
            verticalAlignment: .center
        ) {
            Text(
                "\(option.number)",
                size: 12,
                fontWeight: .semiBold,
                fontDesign: .monospaced,
                color: MacPanel.secondary
            )
            Column(Modifier.empty.weight(1), verticalArrangement: .spacedBy(1)) {
                Text(textPresentation(option.text), size: 13, color: .white)
                if !option.detail.isEmpty {
                    Text(textPresentation(option.detail), size: 11, color: MacPanel.secondary)
                }
            }
        }
    }
#endif
