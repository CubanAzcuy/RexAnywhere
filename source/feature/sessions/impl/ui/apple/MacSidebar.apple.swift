#if targetEnvironment(macCatalyst)
    import CorePresenter
    import CoreUI
    import DataRexApi
    import Foundation
    import SwiftMultiplatform
    import SwiftMultiplatformCupertino
    import SwiftMultiplatformRuntime

    /// The Mac's sidebar, as Rex's own: the row of the window's buttons with the sidebar's switch and a menu, a grey heading for each session,
    /// a short line for each terminal with the open one in a capsule, and small symbols at the bottom.
    @Composable
    func MacSidebar(_ state: SessionsState, _ send: EventSink<SessionsEvent>) {
        let colors = LocalColorScheme.current.isDark ? MacColors.dark : MacColors.light
        let problem = linkText(state.link), openId = LocalOpenTerminalId.current
        Column(Modifier.empty.fillMaxSize()) {
            MacSidebarTop(colors, send)
            LazyColumn(
                Modifier.empty
                    .weight(1)
                    .fillMaxWidth(),
                contentPadding: EdgeInsets(start: 3, top: 0, end: 9, bottom: 8)
            ) { scope in
                if !problem.isEmpty, state.sessions.isEmpty {
                    scope.item(key: "problem") {
                        Text(
                            problem,
                            modifier: Modifier.empty
                                .fillMaxWidth()
                                .padding(horizontal: 8, vertical: 6),
                            size: 12,
                            color: colors.titleOn
                        )
                    }
                }
                for session in state.sessions {
                    scope.item(key: "session " + session.id) { MacHeading(session, colors, send) }
                    scope.items(session.terminals, key: { $0.id }) { terminal in
                        MacRow(terminal, isOpen: terminal.id == openId, colors, send)
                    }
                }
                if state.sessions.isEmpty, problem.isEmpty {
                    scope.item(key: "empty") {
                        Text(
                            "No sessions yet",
                            modifier: Modifier.empty
                                .fillMaxWidth()
                                .padding(top: 24),
                            size: 13,
                            color: colors.title,
                            textAlign: .center
                        )
                    }
                }
            }
            MacSidebarBottom(
                state.needingYou.count,
                note: state.sessions.isEmpty ? "" : problem,
                colors,
                send
            )
        }
    }

    @Composable
    private func MacSidebarTop(_ colors: MacColors, _ send: EventSink<SessionsEvent>) {
        let hide = LocalHideList.current
        Row(
            Modifier.empty
                .fillMaxWidth()
                .height(macTopStrip)
                .padding(start: 84),
            horizontalArrangement: .spacedBy(8),
            verticalAlignment: .center
        ) {
            if let hide {
                MacIconButton(
                    "sidebar.leading",
                    label: "Hide Sidebar",
                    tint: colors.symbol,
                    size: 28,
                    pointSize: 15,
                    onClick: hide.show
                )
            }
            Menu(items: [
                MenuItem("New Session", systemImage: "plus") { send(.newClicked(sessionId: nil)) },
                MenuItem("Servers", systemImage: "server.rack") { send(.serversClicked) }
            ]) {
                Box(Modifier.empty.size(28), contentAlignment: .center) {
                    Icon(
                        systemName: "ellipsis",
                        contentDescription: "More",
                        pointSize: 15,
                        tint: colors.symbol
                    )
                }
            }
        }
    }

    @Composable
    private func MacHeading(
        _ session: RexSession,
        _ colors: MacColors,
        _ send: EventSink<SessionsEvent>
    ) {
        let source = remember { MutableInteractionSource() }
        let isHovered = source.collectIsHoveredAsState().value
        ContextMenu(items: [
            MenuItem("New Tab", systemImage: "plus") { send(.newClicked(sessionId: session.id)) },
            MenuItem("Close Session", systemImage: "trash", role: .destructive) {
                send(.closeSessionClicked(session))
            }
        ]) {
            Row(
                Modifier.empty
                    .fillMaxWidth()
                    .height(31)
                    .hoverable(source)
                    .padding(start: 8, end: 4),
                verticalAlignment: .center
            ) {
                Text(
                    session.label,
                    modifier: Modifier.empty.weight(1),
                    size: 11,
                    fontWeight: .semiBold,
                    color: colors.heading,
                    overflow: .ellipsis,
                    softWrap: false,
                    maxLines: 1
                )
                if isHovered {
                    MacIconButton(
                        "plus",
                        label: "New Tab in \(session.label)",
                        tint: colors.symbol,
                        size: 20,
                        pointSize: 12
                    ) { send(.newClicked(sessionId: session.id)) }
                }
            }
        }
    }

    /// 32 points from line to line, the capsule 29 of them.
    @Composable
    private func MacRow(
        _ terminal: RexTerminal,
        isOpen: Bool,
        _ colors: MacColors,
        _ send: EventSink<SessionsEvent>
    ) {
        let source = remember { MutableInteractionSource() }
        let isHovered = source.collectIsHoveredAsState().value
        let ground = isOpen ? colors.selected : isHovered ? colors.hovered : Color.transparent
        let title = textPresentation(terminalTitle(terminal)), place = terminalPlace(terminal),
            task = textPresentation(terminalTask(terminal))
        // A row has one line: after the name comes the task, and without a title of any kind the place.
        let beside = !task.isEmpty ? task : terminal.title.isEmpty && place != title ? place : ""
        let help = [title, task, place == title ? "" : place]
            .filter { !$0.isEmpty }
            .joined(separator: "\n")
        ContextMenu(items: [
            MenuItem("Close Terminal", systemImage: "trash", role: .destructive) {
                send(.closeTerminalClicked(terminal))
            }
        ]) {
            Box(
                Modifier.empty
                    .fillMaxWidth()
                    .height(32),
                contentAlignment: .center
            ) {
                Row(
                    Modifier.empty
                        .fillMaxWidth()
                        .height(29)
                        .clip(.capsule)
                        .background(ground, shape: .capsule)
                        .border(
                            isOpen ? 0.5 : 0,
                            isOpen ? colors.selectedEdge : .transparent,
                            shape: .capsule
                        )
                        .hoverable(source)
                        .help(help)
                        .clickable(role: .tab) { send(.terminalClicked(terminal)) }
                        .padding(start: 8, end: 6),
                    horizontalArrangement: .spacedBy(7.5),
                    verticalAlignment: .center
                ) {
                    MacBadge(terminal)
                    MacRowTitle(
                        title,
                        place: beside,
                        color: isOpen ? colors.titleOn : colors.title,
                        dim: colors.place
                    )
                    if isHovered {
                        Menu(items: [
                            MenuItem("Open", systemImage: "terminal") {
                                send(.terminalClicked(terminal))
                            },
                            MenuItem("New Tab in This Session", systemImage: "plus") {
                                send(.newClicked(sessionId: terminal.sessionId))
                            }
                        ]) {
                            Box(Modifier.empty.size(18), contentAlignment: .center) {
                                Icon(
                                    systemName: "ellipsis",
                                    contentDescription: "More",
                                    pointSize: 12,
                                    tint: colors.title
                                )
                            }
                        }
                    }
                }
            }
        }
    }

    /// One line, which fades out at the right where there is no more room.
    @Composable
    private func MacRowTitle(_ title: String, place: String, color: Color, dim: Color) {
        let text = AnnotatedString.Builder()
        text.withStyle(SpanStyle(color: color)) { $0.append(title) }
        if !place.isEmpty { text.withStyle(SpanStyle(color: dim)) { $0.append(" " + place) } }
        Box(
            Modifier.empty
                .weight(1)
                .graphicsLayer(compositingStrategy: .offscreen)
                .drawWithContent { scope in
                    scope.drawContent()
                    scope.drawRect(
                        Brush.horizontalGradient(
                            [.black, .transparent],
                            startX: scope.size.width - 22,
                            endX: scope.size.width
                        ),
                        blendMode: .dstIn
                    )
                }
        ) {
            Text(
                text.toAnnotatedString(),
                size: 13,
                color: color,
                overflow: .clip,
                softWrap: false,
                maxLines: 1
            )
        }
    }

    @Composable
    private func MacSidebarBottom(
        _ needing: Int,
        note: String,
        _ colors: MacColors,
        _ send: EventSink<SessionsEvent>
    ) {
        Row(
            Modifier.empty
                .fillMaxWidth()
                .padding(start: 5, end: 9, bottom: 13),
            horizontalArrangement: .spacedBy(6),
            verticalAlignment: .center
        ) {
            MacIconButton("server.rack", label: "Servers", tint: colors.symbol) {
                send(.serversClicked)
            }
            MacIconButton("plus.rectangle.on.rectangle", label: "New Session", tint: colors.symbol)
            { send(.newClicked(sessionId: nil)) }
            // A lost connection is said here, where it moves no row.
            if note.isEmpty {
                Spacer(Modifier.empty.weight(1))
            } else {
                Text(
                    note,
                    modifier: Modifier.empty
                        .weight(1)
                        .help(note),
                    size: 11,
                    color: colors.titleOn,
                    overflow: .ellipsis,
                    softWrap: false,
                    maxLines: 1
                )
            }
            if needing > 0 {
                Box(
                    Modifier.empty
                        .height(22)
                        .clip(.capsule)
                        .background(colors.hovered, shape: .capsule)
                        .clickable(role: .button) { send(.needsYouClicked) }
                        .padding(horizontal: 8),
                    contentAlignment: .center
                ) {
                    Text(
                        needing == 1 ? "1 needs you" : "\(needing) need you",
                        size: 11,
                        fontWeight: .semiBold,
                        color: colors.titleOn,
                        softWrap: false,
                        maxLines: 1
                    )
                }
            }
        }
    }
#endif
