import CoreRex
import DataAlerts
import DataRexApi
import DataServersApi
import SwiftMultiplatformRuntime
import XCTest

/// What the platform was asked to do, written down.
final class FakeAlertSystem: AlertSystem {
    var said: [String] = []
    var kept: [String?] = []
    var opened: (@MainActor (String) -> Void)?
    var disconnected: (@MainActor () -> Void)?

    func post(_ alert: TerminalAlert) { said.append("post \(alert.terminalId): \(alert.title) | \(alert.text) | \(alert.sessionLabel)") }
    func withdraw(terminalId: String) { said.append("withdraw \(terminalId)") }
    func withdrawAll() { said.append("withdraw all") }
    func keepConnection(_ status: String?) { kept.append(status) }
    func listen(opened: @escaping @MainActor (String) -> Void, disconnected: @escaping @MainActor () -> Void) {
        self.opened = opened
        self.disconnected = disconnected
    }
}

/// `work` with the shell, which reports nothing there, saying this.
private func shellSays(_ status: ProgramStatus?) -> RexSnapshot { work.updating(terminal: "b2") { $0.status = status } }

private let working = ProgramStatus(state: .working)
private let asks = ProgramStatus(state: .blocked, waiting: .permission)
private let posted = AlertChange.post(TerminalAlert(terminalId: "b2", title: "shell", text: "Asks for permission", sessionLabel: "work"))
private let withdrawn = AlertChange.withdraw(terminalId: "b2")

final class AlertTests: XCTestCase {
    private func changes(_ looks: [ProgramStatus?], open: String? = nil) -> [[AlertChange]] {
        var book = AlertBook(baseline: shellSays(looks[0]))
        var all: [[AlertChange]] = []
        for status in looks.dropFirst() {
            let next = book.noting(shellSays(status), open: open)
            book = next.book
            all.append(next.changes)
        }
        return all
    }

    func testNothingOnTheFirstLook_alsoForWhatAlreadyWaits() {
        XCTAssertEqual(AlertBook(baseline: work).noting(work, open: nil).changes, [])
        XCTAssertEqual(changes([asks, asks]), [[]])
    }

    func testBlockedIsSaidOnce_andTakenAwayWhenItEnds() {
        XCTAssertEqual(changes([working, asks, asks, working]), [[posted], [], [withdrawn]])
        XCTAssertEqual(changes([nil, asks, nil]), [[posted], [withdrawn]])
    }

    func testDoneAndErrorOnlyAfterWorking() {
        let done = AlertChange.post(TerminalAlert(terminalId: "b2", title: "shell", text: "Done", sessionLabel: "work"))
        XCTAssertEqual(changes([working, ProgramStatus(state: .done), working]), [[done], [withdrawn]])
        XCTAssertEqual(changes([working, ProgramStatus(state: .error, message: "Build failed")]),
                       [[.post(TerminalAlert(terminalId: "b2", title: "shell", text: "Build failed", sessionLabel: "work"))]])
        XCTAssertEqual(changes([nil, ProgramStatus(state: .done), ProgramStatus(state: .idle)]), [[], []])
        // Blocked and then done without working in between: the question is taken away, nothing new is said.
        XCTAssertEqual(changes([working, asks, ProgramStatus(state: .done)]), [[posted], [withdrawn]])
    }

    func testAnotherQuestionReplaces_aNewTitleDoesNot() {
        let other = ProgramStatus(state: .blocked, waiting: .question)
        XCTAssertEqual(changes([working, asks, other]),
                       [[posted], [.post(TerminalAlert(terminalId: "b2", title: "shell", text: "Asks a question", sessionLabel: "work"))]])
        let first = AlertBook(baseline: shellSays(working)).noting(shellSays(asks), open: nil)
        let renamed = shellSays(asks).updating(terminal: "b2") { $0.title = "another" }
        XCTAssertEqual(first.book.noting(renamed, open: nil).changes, [])
    }

    func testTheOpenTerminalIsNotSaid_andOpeningTakesItAway() {
        XCTAssertEqual(changes([working, asks], open: "b2"), [[]])
        let first = AlertBook(baseline: shellSays(working)).noting(shellSays(asks), open: nil)
        let opened = first.book.noting(shellSays(asks), open: "b2")
        XCTAssertEqual(opened.changes, [withdrawn])
        // Left again while it still waits: the person has seen it.
        XCTAssertEqual(opened.book.noting(shellSays(asks), open: nil).changes, [])
    }

    func testAClosedTerminalIsTakenAway() {
        let first = AlertBook(baseline: shellSays(working)).noting(shellSays(asks), open: nil)
        XCTAssertEqual(first.book.noting(RexSnapshot(), open: nil).changes, [withdrawn])
    }

    func testANewTerminalThatBlocksLaterIsSaid() {
        let book = AlertBook(baseline: RexSnapshot()).noting(shellSays(nil), open: nil).book
        XCTAssertEqual(book.noting(shellSays(asks), open: nil).changes, [posted])
    }
}

@MainActor
final class AlertWatcherTests: XCTestCase {
    private let rex = FakeRex(), servers = FakeServers(), system = FakeAlertSystem()

    private func watcher() -> AlertWatcher {
        servers.all = [SavedServer(address: "x", name: "Mac")]
        let watcher = AlertWatcher(rex: rex, servers: servers, alertSystem: system)
        watcher.start()
        return watcher
    }

    func testItSaysNothingUntilConnected_thenFollows_alsoThroughALostLink() {
        let watcher = watcher()
        rex.link = .connecting("x")
        rex.snapshot = shellSays(working)
        XCTAssertEqual(system.kept, [])
        rex.link = .connected("x")
        XCTAssertEqual(system.kept, ["Connected to Mac"])
        system.said = []
        rex.link = .failed("x", reason: "gone")
        rex.snapshot = shellSays(asks)
        XCTAssertEqual(system.said, ["post b2: shell | Asks for permission | work"])
        XCTAssertEqual(system.kept.last, "Reconnecting to Mac")
        rex.link = .connected("x")
        watcher.showing("b2")
        XCTAssertEqual(system.said.last, "withdraw b2")
    }

    func testTheSettingOff_takesAllAwayAndKeepsNothing_andOnStartsAfresh() {
        let watcher = watcher()
        rex.snapshot = shellSays(working)
        rex.link = .connected("x")
        servers.notifiesWhenWaiting = false
        system.said = []
        rex.snapshot = shellSays(asks)
        XCTAssertEqual(system.said, [])
        XCTAssertEqual(system.kept, ["Connected to Mac", nil])
        servers.notifiesWhenWaiting = true
        XCTAssertEqual(system.said, [])                 // already waiting: a first look again
        XCTAssertEqual(system.kept.last, "Connected to Mac")
        withExtendedLifetime(watcher) {}
    }

    func testDisconnectAndATapComeFromThePlatform() {
        let watcher = watcher()
        rex.link = .connected("x")
        system.opened?("b2")
        XCTAssertEqual(watcher.requested.value, "b2")
        system.disconnected?()
        XCTAssertEqual(rex.link, .none)
        XCTAssertEqual(system.kept, ["Connected to Mac", nil])
    }
}
