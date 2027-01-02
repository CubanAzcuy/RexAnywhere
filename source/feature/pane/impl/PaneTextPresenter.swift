import CoreNavigation
import CorePresenter
import DataRexApi
import FeaturePaneApi
import SafeDI
import SwiftMultiplatformRuntime

/// A terminal's text as it was when the page was opened, to select from and copy. It isn't read again and again: that would take the
/// selection away.
@Instantiable
public struct PaneTextPresenter: Presenter, Instantiable {
    @Forwarded private let key: PaneText
    @Received private let rex: any RexRepository
    @Received private let toaster: Toaster
    @Received private let copier: Copier

    public init(key: PaneText, rex: any RexRepository, toaster: Toaster, copier: Copier) {
        self.key = key
        self.rex = rex
        self.toaster = toaster
        self.copier = copier
    }

    @Composable
    public func present(navigator: any Navigator) -> Screen<PaneTextState, PaneTextEvent> {
        let mode = rememberRetainedSaveable { TextMode.unwrapped }
        let showsLinks = rememberRetained { mutableStateOf(false) }
        let read = rememberRetained { mutableStateOf(ReadText?.none) }
        let failure = remember { mutableStateOf("") }
        // Only this terminal is watched, not the whole snapshot.
        let id = key.terminalId
        let own = remember(id) { computedStateOf { rex.snapshot.terminal(id) } }
        let terminal = own.value, wanted = mode.value

        if let terminal { ReadWhenShown(terminal, wanted, read, failure) }

        // Without a link or without the terminal nothing is read, so the page says why instead of waiting.
        let unreadable =
            switch rex.link {
            case .none: "Not connected"
            case .connecting(let address): "Connecting to \(withoutPassword(address))…"
            case .failed(_, let reason): reason
            case .connected: terminal == nil ? "This terminal is closed." : failure.value
            }

        let current = read.value?.mode == wanted ? read.value : nil
        let eventSink = rememberEventSink { (event: PaneTextEvent) in
            switch event {
            case .modeClicked(let new): mode.value = new
            case .copyAllClicked:
                guard let text = current?.text, !text.isEmpty else {
                    return toaster.show("Nothing to copy yet.")
                }
                copier.copy(text)
            case .linksClicked: showsLinks.value = true
            case .linksDismissed: showsLinks.value = false
            case .linkClicked(let link):
                copier.copy(link)
                showsLinks.value = false
            case .backClicked: navigator.back()
            }
        }
        return Screen(
            PaneTextState(
                mode: wanted,
                text: current?.text,
                links: current?.links ?? [],
                showsLinks: showsLinks.value,
                problem: unreadable
            ),
            eventSink
        )
    }

    /// Reads the terminal's text once for each way it is wanted.
    @Composable
    private func ReadWhenShown(
        _ terminal: RexTerminal,
        _ wanted: TextMode,
        _ read: MutableState<ReadText?>,
        _ failure: MutableState<String>
    ) {
        StartedEffect(terminal.id) {
            await copyWhatProgramsCopy(in: terminal, from: rex, to: copier)
        }
        if case .connected = rex.link {
            StartedEffect(wanted) {
                guard read.value?.mode != wanted else { return }
                failure.value = ""
                do {
                    // Links are looked for in the unwrapped text, where one that was wrapped is whole.
                    let unwrapped = try await rex.text(of: terminal, unwrapped: true)
                    let text = wanted == .unwrapped
                        ? unwrapped : try await rex.text(of: terminal, unwrapped: false)
                    if !Task.isCancelled {
                        read.value = ReadText(
                            mode: wanted,
                            text: text,
                            links: findLinks(in: unwrapped)
                        )
                    }
                } catch {
                    if let why = problem(error) { failure.value = why }
                }
            }
        }
    }
}

/// What was read, and as which.
struct ReadText: Hashable {
    var mode: TextMode
    var text: String
    var links: [String]
}
