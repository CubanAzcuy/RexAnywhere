import CoreUI
import FeatureNewTerminalApi
import FeaturePaneApi
import FeatureServersApi
import FeatureSessionsApi
import Foundation
import SwiftMultiplatform
import SwiftMultiplatformCupertino
import SwiftMultiplatformNavigation
import SwiftMultiplatformNavigationUI
import SwiftMultiplatformRuntime
import UIKit

/// The key of an effect that runs once.
private let once = true

#if targetEnvironment(macCatalyst)
    let rexPlatformName = "macos"
#else
    let rexPlatformName = "ios"
#endif

/// Started from a terminal of Rex, the app finds that server in `REX_SERVER`, which Rex sets in each of its terminals.
func rexServerOfThisComputer() -> String? { ProcessInfo.processInfo.environment["REX_SERVER"] }

/// The back stack in the system's navigation stack: its bar, back button and swipe. With room for it, the sessions are a narrow list and
/// the open terminal is beside them.
@Composable
func AppNavigation(
    _ backStack: NavBackStack,
    decorators: [any NavEntryDecorator],
    entry: @escaping (AnyNavKey) -> NavEntry
) {
    let entries = rememberDecoratedNavEntries(
        backStack: backStack,
        entryDecorators: decorators,
        entryProvider: entry
    )
    let columns = remember { mutableStateOf(NavigationSplitViewVisibility.all) }
    #if DEBUG
        DebugStart(backStack)
    #endif
    #if targetEnvironment(macCatalyst)
        let two = hasTwoColumns() && entries.first?.key.as(Servers.self) == nil
        MacWindowChrome(two)
        SidebarMenu(columns)
        if two { MacColumns(backStack, entries, columns) } else { SystemStack(backStack, entries) }
    #else
        if hasTwoColumns() {
            let lists = entries.filter { $0.paneRole != .detail },
                details = entries.last { $0.paneRole == .detail }
            CompositionLocalProvider(LocalOpenTerminalId.provides(openTerminalId(details?.key))) {
                Columns(
                    list: {
                        CompositionLocalProvider(LocalAppColumn.provides(.list)) {
                            SystemStack(backStack, lists, keeping: details.map { [$0.key] } ?? [])
                        }
                    },
                    details: {
                        CompositionLocalProvider(LocalAppColumn.provides(.detail)) {
                            Details(details)
                        }
                    }
                )
            }
        } else {
            SystemStack(backStack, entries)
        }
    #endif
}

/// Not `@Composable`, for the reason `SystemStack` isn't.
private func Details(_ details: NavEntry?) {
    key(details?.contentKey ?? "") {
        if let details {
            details.content()
        } else {
            ContentUnavailableView(
                "No terminal selected",
                systemImage: "terminal",
                description: "Choose one in the list, or start a new one."
            )
        }
    }
}

#if targetEnvironment(macCatalyst)
    /// The window as Rex's own: its buttons in a taller title bar with no title, the sidebar straight on the window's ground, and the open
    /// terminal or page in a rounded panel close to the edges. The sidebar's right edge can be dragged.
    @Composable
    private func MacColumns(
        _ backStack: NavBackStack,
        _ entries: [NavEntry],
        _ columns: MutableState<NavigationSplitViewVisibility>
    ) {
        let lists = entries.filter { $0.paneRole != .detail },
            details = entries.last { $0.paneRole == .detail }
        let dark = LocalColorScheme.current.isDark
        let colors = dark ? MacColors.dark : MacColors.light
        let width = remember { mutableStateOf(158.0) }
        let drag = rememberDraggableState { delta in
            width.value = min(360, max(150, width.value + Double(delta)))
        }
        let isShown = columns.value != .detailOnly
        let side = CGFloat(width.value)
        let shape = Shape.continuous(MacPanel.radius)
        Box(
            Modifier.empty
                .fillMaxSize()
                .background(Brush.verticalGradient([colors.sidebarTop, colors.sidebarBottom]))
        ) {
            MacTitlebarClaim()
            Row(Modifier.empty.fillMaxSize()) {
                if isShown, let list = lists.first {
                    MacListColumn(
                        list,
                        openId: openTerminalId(details?.key),
                        columns,
                        Modifier.empty.width(side)
                    )
                }
                Box(
                    Modifier.empty
                        .weight(1)
                        .fillMaxHeight()
                        .padding(
                            start: isShown ? 0 : MacPanel.margin,
                            top: MacPanel.margin,
                            end: MacPanel.margin,
                            bottom: MacPanel.margin
                        )
                        .clip(shape)
                        .background(MacPanel.ground, shape: shape)
                        .border(1, dark ? MacPanel.border : Color(0x1F000000), shape: shape)
                ) {
                    CompositionLocalProvider(
                        LocalAppColumn.provides(.detail),
                        LocalShowList.provides(isShown ? nil : ShowList { columns.value = .all })
                    ) {
                        MacDetails(backStack, lists.count > 1 ? lists.last : nil, details)
                    }
                }
            }
            if isShown { MacSidebarEdge(drag, side: side) }
        }
    }

    /// The strip the sidebar's width is dragged by.
    @Composable
    private func MacSidebarEdge(_ drag: any DraggableState, side: CGFloat) {
        Box(
            Modifier.empty
                .offset(x: side - 5, y: 0)
                .width(8)
                .fillMaxHeight()
                .draggable(drag, orientation: .horizontal)
        )
    }

    @Composable
    private func MacListColumn(
        _ list: NavEntry,
        openId: String?,
        _ columns: MutableState<NavigationSplitViewVisibility>,
        _ modifier: Modifier = .empty
    ) {
        Box(modifier.fillMaxHeight()) {
            CompositionLocalProvider(
                LocalAppColumn.provides(.list),
                LocalOpenTerminalId.provides(openId),
                LocalHideList.provides(ShowList { columns.value = .detailOnly })
            ) { Entry(list) }
        }
    }

    /// The sidebar's switch and the panel's buttons stand in the title bar's row, where AppKit keeps the clicks for itself. The library hands them
    /// on to a page that has a toolbar of its own there, so one is here, too small to be seen.
    @Composable
    private func MacTitlebarClaim() {
        Box(
            Modifier.empty
                .size(1)
                .alpha(0)
                .clipToBounds()
        ) { NavigationStack(root: { MacNothing() }) }
        // The library asks for the tall toolbar as it takes the row.
        LaunchedEffect(once) { _ in
            try? await Task.sleep(nanoseconds: 300_000_000)
            macScene()?.titlebar?.toolbarStyle = .unifiedCompact
        }
    }

    @Composable
    private func MacNothing() {}

    /// What the panel has: a page of the list's side that was opened over it (the servers), else the form for a new terminal, else the terminal.
    @Composable
    private func MacDetails(_ backStack: NavBackStack, _ page: NavEntry?, _ details: NavEntry?) {
        if let page {
            MacPage("Servers", backStack, page)
        } else if let details, let form = details.key.as(NewTerminal.self) {
            MacPage(form.sessionId == nil ? "New Session" : "New Tab", backStack, details)
        } else {
            DarkTheme {
                Box(Modifier.empty.fillMaxSize()) {
                    Details(details)
                    // A terminal has the button in its title strip; with none open it stands here.
                    if details == nil { MacShowSidebar() }
                }
            }
        }
    }

    @Composable
    private func MacShowSidebar() {
        if let showList = LocalShowList.current {
            Row(
                Modifier.empty
                    .height(MacPanel.strip)
                    .padding(start: 80),
                verticalAlignment: .center
            ) {
                MacIconButton(
                    "sidebar.leading",
                    label: "Show Sidebar",
                    tint: MacPanel.secondary,
                    size: 28,
                    pointSize: 15,
                    onClick: showList.show
                )
            }
        }
    }

    /// A page in the panel: a title line as the terminal's, with a button that closes it.
    @Composable
    private func MacPage(_ title: String, _ backStack: NavBackStack, _ entry: NavEntry) {
        let colors = LocalColorScheme.current, showList = LocalShowList.current
        Column(
            Modifier.empty
                .fillMaxSize()
                .background(colors.isDark ? MacPanel.ground : colors.groupedBackground)
        ) {
            Row(
                Modifier.empty
                    .fillMaxWidth()
                    .height(MacPanel.strip)
                    .padding(start: showList == nil ? 11 : 80, end: 8),
                horizontalArrangement: .spacedBy(8),
                verticalAlignment: .center
            ) {
                if let showList {
                    MacIconButton(
                        "sidebar.leading",
                        label: "Show Sidebar",
                        tint: colors.secondaryLabel,
                        size: 28,
                        pointSize: 15,
                        onClick: showList.show
                    )
                }
                Text(
                    title,
                    modifier: Modifier.empty.weight(1),
                    size: 13,
                    fontWeight: .medium,
                    color: colors.label
                )
                MacIconButton("xmark", label: "Close", tint: colors.secondaryLabel, pointSize: 12) {
                    backStack.setKeys(backStack.keys.filter { $0 != entry.key })
                }
            }
            Box(
                Modifier.empty
                    .weight(1)
                    .fillMaxWidth()
                    .clipToBounds()
            ) { Entry(entry) }
        }
    }

    /// An entry's own state goes with its key.
    private func Entry(_ entry: NavEntry) {
        key(entry.contentKey) { entry.content() }
    }

    /// The title bar of a window with two columns: no title, and an empty toolbar, which makes it as high as Rex's. A window of one column gets
    /// back the bar it had. (A scene's `titlebar` can't be kept in a variable: the class behind it has no symbol to link.)
    @Composable
    private func MacWindowChrome(_ isOn: Bool) {
        let before = remember { mutableStateOf(MacBarBefore?.none) }
        DisposableEffect(isOn) {
            if isOn { MainActor.assumeIsolated { before.value = setMacBar() } }
            return {
                MainActor.assumeIsolated {
                    if let was = before.value { restoreMacBar(was) }
                    before.value = nil
                }
            }
        }
    }

    private struct MacBarBefore {
        var title: UITitlebarTitleVisibility
        var toolbar: NSToolbar?
        var style: UITitlebarToolbarStyle
    }

    @MainActor
    private func macScene() -> UIWindowScene? {
        UIApplication.shared.connectedScenes.first { $0 is UIWindowScene } as? UIWindowScene
    }

    @MainActor
    private func setMacBar() -> MacBarBefore? {
        guard let scene = macScene(), let title = scene.titlebar?.titleVisibility,
            let style = scene.titlebar?.toolbarStyle
        else { return nil }
        let was = MacBarBefore(title: title, toolbar: scene.titlebar?.toolbar, style: style)
        scene.titlebar?.titleVisibility = .hidden
        scene.titlebar?.toolbar = NSToolbar(identifier: "RexAnywhere")
        scene.titlebar?.toolbarStyle = .unifiedCompact
        return was
    }

    @MainActor
    private func restoreMacBar(_ was: MacBarBefore) {
        macScene()?.titlebar?.titleVisibility = was.title
        macScene()?.titlebar?.toolbar = was.toolbar
        macScene()?.titlebar?.toolbarStyle = was.style
    }

    @Composable
    private func SidebarMenu(_ columns: MutableState<NavigationSplitViewVisibility>) {
        let isHidden = columns.value == .detailOnly
        CommandMenu(
            "Go",
            items: [
                MenuItem(
                    isHidden ? "Show Sidebar" : "Hide Sidebar",
                    shortcut: KeyboardShortcut("s", modifiers: [.command, .control])
                ) {
                    columns.value = isHidden ? .all : .detailOnly
                }
            ]
        )
    }
#else
    /// iPad: both columns always show.
    private func Columns(list: @escaping () -> Void, details: @escaping () -> Void) {
        Row(Modifier.empty.fillMaxSize()) {
            Box(
                Modifier.empty
                    .width(320)
                    .fillMaxHeight()
            ) { list() }
            Divider(vertical: true)
            Box(
                Modifier.empty
                    .weight(1)
                    .fillMaxHeight()
            ) { NavigationStack(root: details) }
        }
    }
#endif

#if DEBUG
    /// For screenshots without touching: `REX_WINDOW=500x800` holds the Mac's window at that size, `REX_APPEARANCE=light` draws the Mac's window light or dark whatever the system has, and `REX_OPEN` is `servers`, `new`, `new:<session id>`, `pane:<terminal id>` or `text:<terminal id>`, shown once at the start.
    @Composable
    private func DebugStart(_ backStack: NavBackStack) {
        LaunchedEffect(once) { _ in
            #if targetEnvironment(macCatalyst)
                debugWindowSize(ProcessInfo.processInfo.environment["REX_WINDOW"] ?? "")
                debugAppearance(ProcessInfo.processInfo.environment["REX_APPEARANCE"] ?? "")
            #endif
            let opened = debugScreen(ProcessInfo.processInfo.environment["REX_OPEN"] ?? "")
            if let opened { backStack.setKeys([AnyNavKey(Sessions()), opened]) }
        }
    }

    #if targetEnvironment(macCatalyst)
        @MainActor
        private func debugAppearance(_ text: String) {
            guard text == "light" || text == "dark" else { return }
            for case let scene as UIWindowScene in UIApplication.shared.connectedScenes {
                for window in scene.windows {
                    window.overrideUserInterfaceStyle = text == "light" ? .light : .dark
                }
            }
        }

        @MainActor
        private func debugWindowSize(_ text: String) {
            let parts = text
                .split(separator: "x")
                .compactMap { Double($0) }
            guard parts.count == 2 else { return }
            let size = CGSize(width: parts[0], height: parts[1])
            for case let scene as UIWindowScene in UIApplication.shared.connectedScenes {
                scene.sizeRestrictions?.minimumSize = size
                scene.sizeRestrictions?.maximumSize = size
            }
        }
    #endif

    private func debugScreen(_ name: String) -> AnyNavKey? {
        let parts = name
            .split(separator: ":", maxSplits: 1)
            .map(String.init)
        let rest = parts.count > 1 ? parts[1] : nil
        switch parts.first {
        case "servers": return AnyNavKey(Servers())
        case "new": return AnyNavKey(NewTerminal(sessionId: rest))
        case "pane": return rest.map { AnyNavKey(Pane(terminalId: $0)) }
        case "text": return rest.map { AnyNavKey(PaneText(terminalId: $0)) }
        default: return nil
        }
    }
#endif

/// `shown` in the system's navigation stack. `rest` stays on the back stack behind them: the details, which have the other column.
/// Not `@Composable`: it runs whenever `AppNavigation` does, as entries that are equal can still hold newer content.
private func SystemStack(
    _ backStack: NavBackStack,
    _ shown: [NavEntry],
    keeping rest: [AnyNavKey] = []
) {
    let path = Binding(
        get: {
            shown
                .dropFirst()
                .map(\.key)
        },
        set: { backStack.setKeys([shown[0].key] + $0 + rest) }
    )
    NavigationStack(
        path: path,
        root: { shown[0].content() },
        destination: { key in
            shown
                .first { $0.key == key }?
                .content()
        }
    )
}
