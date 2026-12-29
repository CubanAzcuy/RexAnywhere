import CorePresenter
import CoreRex
import DataRexApi
@testable import DataRexImpl
import FeaturePaneApi
@testable import FeaturePaneImpl
import XCTest

/// What was sent arrives also when its page is left; what belongs to the page goes with it.
@MainActor
final class SendingTests: XCTestCase {
    private let rex = FakeRex(), toaster = Toaster()
    private lazy var sender = TerminalSender(rex: rex, toaster: toaster)
    private var toasts: [String] = []

    override func setUp() async throws {
        rex.snapshot = work
        rex.link = .connected("x")
        rex.terminalModes["b1"] = agentModes
        rex.typingDelay = .milliseconds(50)
        _ = toaster.attach { [unowned self] in toasts.append($0) }
    }

    private func pane() -> PresenterTester<PanePresenter> {
        PresenterTester { [rex, toaster, sender] in PanePresenter(key: Pane(terminalId: "b1"), rex: rex, toaster: toaster, copier: Copier(), sender: sender) }
    }

    func testLeaving_keepsWhatWasSent_inOrder_andDropsTheScrolls() async throws {
        let screen = pane()
        try await screen.state { $0.scrollsHistory }
        screen.send(.typed("a"))
        sender.add(.scrolled(-2), to: agent)
        screen.send(.keyClicked(TerminalKey("c")))
        sender.add(.scrolled(-3), to: agent)
        screen.send(.draftChanged("run"))
        screen.send(.sendClicked)
        screen.stop()
        try await Task.sleep(for: .milliseconds(500))
        XCTAssertEqual(rex.inOrder, ["a", "^C"])
        XCTAssertEqual(rex.sent, ["run"])
        XCTAssertEqual(rex.scrolled, [])
        XCTAssertEqual(toasts, [])
    }

    func testComingBack_showsWhatIsStillOnItsWay() async throws {
        rex.holdsUploads = true
        let first = pane()
        try await first.settle()
        first.send(.filesPicked([OutgoingFile(name: "a.bin", bytes: [1, 2])]))
        first.send(.draftChanged("run"))
        rex.typingDelay = .milliseconds(400)
        first.send(.sendClicked)
        first.stop()
        let again = pane()
        try await again.state { $0.isSending && $0.upload != nil }
        rex.holdsUploads = false
        try await again.state { !$0.isSending && $0.upload == nil }
        XCTAssertEqual(rex.sent, ["run"])
        XCTAssertEqual(rex.uploads.count, 1)
    }

    func testAFailureAfterLeaving_namesTheTerminal() async throws {
        rex.failure = RexFailure(code: "not_found", message: "block not found", status: 404)
        let screen = pane()
        try await screen.settle()
        screen.send(.draftChanged("run"))
        screen.send(.sendClicked)
        screen.stop()
        try await Task.sleep(for: .milliseconds(300))
        XCTAssertEqual(toasts, ["Fix the login: block not found"])
    }
}
