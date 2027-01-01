import CoreNavigation
import CorePresenter
import CoreRex
import CoreWebSocket
import DataRexApi
@testable import DataRexImpl
import FeaturePaneApi
@testable import FeaturePaneImpl
import SwiftMultiplatformNavigation
import XCTest

@MainActor
final class CopyTests: XCTestCase {
    private let rex = FakeRex(), toaster = Toaster(), copier = Copier()
    private var copied: [String] = [], said: [String?] = [], toasts: [String] = []

    override func setUp() async throws {
        rex.snapshot = work
        rex.link = .connected("x")
        _ = copier.attach { [unowned self] text, message in
            copied.append(text)
            said.append(message)
        }
        _ = toaster.attach { [unowned self] in toasts.append($0) }
    }

    private func page() -> PresenterTester<PaneTextPresenter> {
        PresenterTester { [rex, toaster, copier] in PaneTextPresenter(key: PaneText(terminalId: "b2"), rex: rex, toaster: toaster, copier: copier) }
    }

    private func pane() -> PresenterTester<PanePresenter> {
        PresenterTester { [rex, toaster, copier] in PanePresenter(key: Pane(terminalId: "b2"), rex: rex, toaster: toaster, copier: copier, sender: TerminalSender(rex: rex, toaster: toaster)) }
    }

    func testTextPage_loads_switches_andCopiesAll() async throws {
        rex.screens["b2"] = "see https://exa\nmple.com/a"
        rex.unwrappedTexts["b2"] = "see https://example.com/a"
        let screen = page()
        let first = try await screen.state { $0.text != nil }
        XCTAssertEqual(first.mode, .unwrapped)
        XCTAssertEqual(first.text, "see https://example.com/a")
        XCTAssertEqual(first.links, ["https://example.com/a"])
        screen.send(.modeClicked(.screen))
        let second = try await screen.state { $0.mode == .screen && $0.text != nil }
        XCTAssertEqual(second.text, "see https://exa\nmple.com/a")
        XCTAssertEqual(second.links, ["https://example.com/a"])
        XCTAssertEqual(rex.textReads, [true, true, false])
        screen.send(.copyAllClicked)
        screen.send(.linksClicked)
        try await screen.state { $0.showsLinks }
        screen.send(.linkClicked("https://example.com/a"))
        try await screen.state { !$0.showsLinks }
        XCTAssertEqual(copied, ["see https://exa\nmple.com/a", "https://example.com/a"])
        XCTAssertEqual(said, [nil, nil])
        screen.send(.backClicked)
        XCTAssertEqual(screen.navigator.calls, [.back])
    }

    func testTextPage_saysWhyThereIsNoText() async throws {
        rex.failure = RexFailure(code: "not_found", message: "block not found", status: 404)
        let screen = page()
        try await screen.state { !$0.problem.isEmpty }
        screen.send(.copyAllClicked)
        try await screen.settle()
        XCTAssertEqual(copied, [])
    }

    func testPane_copiesTheScreen_andOpensTheTextPage() async throws {
        rex.screens["b2"] = "one\ntwo"
        let screen = pane()
        try await screen.state { !$0.screen.isEmpty }
        screen.send(.copyScreenClicked)
        screen.send(.selectTextClicked)
        try await screen.settle()
        XCTAssertEqual(copied, ["one\ntwo"])
        XCTAssertEqual(screen.navigator.calls, [.push(AnyNavKey(PaneText(terminalId: "b2")))])
    }

    func testPane_whatAProgramCopies_isCopied_onlyForTheOpenTerminal_andOnlyWhileShown() async throws {
        let screen = pane()
        try await screen.settle()
        rex.programCopied(ProgramCopy(terminalId: "b1", text: "another terminal's"))
        rex.programCopied(ProgramCopy(terminalId: "b2", text: "from here"))
        rex.programCopied(ProgramCopy(terminalId: "b2", id: 7, bytes: 100_000))
        try await screen.settle()
        XCTAssertEqual(copied, ["from here", "read 7"])
        XCTAssertEqual(said, ["Copied from the terminal", "Copied from the terminal"])
        screen.cover()
        try await screen.settle()
        rex.programCopied(ProgramCopy(terminalId: "b2", text: "behind another screen"))
        try await screen.settle()
        XCTAssertEqual(copied.count, 2)
    }

    func testPane_aCancelledSend_saysNothing_andKeepsWhatFollows() async throws {
        rex.failure = CancellationError()
        rex.typingDelay = .milliseconds(20)
        let screen = pane()
        screen.send(.typed("a"))
        screen.send(.keyClicked(TerminalKey("c")))
        // The key waits behind the slow typing, so it is waited for rather than given a fixed time.
        try await screen.until { rex.pressed == ["^C"] }
        try await screen.settle()
        XCTAssertEqual(toasts, [])
        XCTAssertEqual(rex.pressed, ["^C"])
        screen.send(.draftChanged("hello"))
        screen.send(.sendClicked)
        try await screen.settle()
        XCTAssertEqual(toasts, [])
        XCTAssertNil(problem(CancellationError()))
        XCTAssertEqual(problem(RexFailure(code: "not_found", message: "block not found", status: 404)), "block not found")
    }

    func testNavigator_theTextOpensOverTheTerminal_andBackReturns() {
        let terminal = AnyNavKey(Pane(terminalId: "b2")), text = AnyNavKey(PaneText(terminalId: "b2"))
        let stack = NavBackStack(initial: [terminal])
        let isDetail: (AnyNavKey) -> Bool = { $0.as(Pane.self) != nil || $0.as(PaneText.self) != nil }
        BackStackNavigator(stack, screen: terminal, hasTwoColumns: true, isDetail: isDetail, isOnTop: { $0.as(PaneText.self) != nil }).push(PaneText(terminalId: "b2"))
        XCTAssertEqual(stack.keys, [terminal, text])
        BackStackNavigator(stack, screen: text, hasTwoColumns: true, isDetail: isDetail).back()
        XCTAssertEqual(stack.keys, [terminal])
    }

    func testLinks_addressesAndPaths_newestFirst_once() {
        let text = """
        Open https://example.com/a?b=1&c=(2). Then (see http://localhost:8080/x).
        [docs](https://docs.example.com/page) and /usr/local/bin/rex, ~/code/app/main.swift:12: error
        --out=/tmp/out "/var/log/a b" /Users/me/ai\\ docs/x.md
        src/main.swift and/or // comment │ /etc/hosts│ ~/ / /
        again https://example.com/a?b=1&c=(2)
        """
        XCTAssertEqual(findLinks(in: text), ["https://example.com/a?b=1&c=(2)", "/etc/hosts", "/Users/me/ai\\ docs/x.md", "/var/log/a", "/tmp/out",
                                             "~/code/app/main.swift:12", "/usr/local/bin/rex", "https://docs.example.com/page", "http://localhost:8080/x"])
        XCTAssertEqual(findLinks(in: "https:// http://. nothing /"), [])
        XCTAssertEqual(findLinks(in: (1...40).map { "/f/\($0)" }.joined(separator: " ")).count, 30)
        XCTAssertEqual(findLinks(in: (1...40).map { "/f/\($0)" }.joined(separator: " ")).first, "/f/40")
    }

    func testTextBlocks_joinToTheWholeText() {
        let text = (1...250).map(String.init).joined(separator: "\n") + "\n\nend"
        XCTAssertEqual(textBlocks(text).count, 3)
        XCTAssertEqual(textBlocks(text).joined(separator: "\n"), text)
    }

    /// With `REX_LIVE=1`: in a session of its own on the server at `$REX_SERVER`, which it kills again.
    func testLive_textIsReadUnwrapped_andWhatAProgramCopiesComes() async throws {
        let environment = ProcessInfo.processInfo.environment
        try XCTSkipUnless(environment["REX_LIVE"] == "1")
        let address = environment["REX_SERVER"] ?? "http://127.0.0.1:7777"
        let live = LiveRexRepository(webSockets: CountingDialer(compression: true), rexClient: RexClient(name: "RexAnywhere tests", version: "0.1", platform: "other"))
        live.connect(to: address)
        defer { live.disconnect() }
        try await wait { live.link == .connected(address) }
        let long = "https://example.com/" + String(repeating: "abcdefghij", count: 40)
        let command = "echo \(long); sleep 2; printf '\\033]52;c;%s\\a' \"$(printf 'hello from osc52' | base64)\"; "
            + "printf '\\033]52;c;%s\\a' \"$(head -c 200000 /dev/zero | tr '\\0' x | base64 | tr -d '\\n')\"; cat > /dev/null"
        var copies = live.programCopies().makeAsyncIterator()
        let made = try await live.newSession(label: "ra-copy-test-live", TerminalProgram(command: command))
        try await wait { live.snapshot.terminal(made) != nil }
        let terminal = try XCTUnwrap(live.snapshot.terminal(made))
        do {
            let small = await copies.next()
            let first = try XCTUnwrap(small)
            XCTAssertEqual(first.terminalId, made)
            let firstText = try await live.text(of: first, in: terminal)
            XCTAssertEqual(firstText, "hello from osc52")
            let big = await copies.next()
            let second = try XCTUnwrap(big)
            let secondText = try await live.text(of: second, in: terminal)
            XCTAssertEqual(secondText.utf8.count, 200_000)
            print("REX_LIVE copy of 200000 bytes: told in the event:", second.text != nil)
            let unwrapped = try await live.text(of: terminal, unwrapped: true)
            let wrapped = try await live.text(of: terminal, unwrapped: false)
            XCTAssertTrue(unwrapped.contains(long))
            XCTAssertFalse(wrapped.contains(long))
            XCTAssertTrue(wrapped.replacingOccurrences(of: "\n", with: "").contains(long))
        } catch { XCTFail(describe(error)) }
        try await live.close(session: terminal.sessionId)
    }

    private func wait(_ isIt: () -> Bool) async throws {
        for _ in 0..<500 where !isIt() { try await Task.sleep(for: .milliseconds(10)) }
        XCTAssertTrue(isIt())
    }
}
