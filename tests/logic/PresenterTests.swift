import CoreNavigation
import CorePresenter
import DataRexApi
import DataServersApi
import FeatureNewTerminalApi
@testable import FeatureNewTerminalImpl
import FeaturePaneApi
@testable import FeaturePaneImpl
import FeatureServersApi
@testable import FeatureServersImpl
import FeatureSessionsApi
@testable import FeatureSessionsImpl
import SwiftMultiplatformNavigation
import XCTest

@MainActor
final class PresenterTests: XCTestCase {
    private let rex = FakeRex(), servers = FakeServers(), toaster = Toaster()

    func testServers_anAddressIsSavedConnectedAndOpened() async throws {
        let screen = PresenterTester { [rex, servers] in ServersPresenter(rex: rex, servers: servers) }
        screen.send(.addressChanged("not an address://"))
        screen.send(.connectClicked)
        try await screen.state { !$0.problem.isEmpty }
        XCTAssertEqual(rex.link, .none)
        screen.send(.addressChanged("mac-mini:7777"))
        screen.send(.connectClicked)
        try await screen.state { $0.servers == [SavedServer(address: "http://mac-mini:7777")] && $0.address.isEmpty }
        XCTAssertEqual(rex.link, .connected("http://mac-mini:7777"))
        XCTAssertEqual(servers.current, "http://mac-mini:7777")
        XCTAssertEqual(screen.navigator.calls, [.goTo([AnyNavKey(Sessions())])])
    }

    func testServers_anEditedServerTakesThePlaceOfWhatItWas() async throws {
        servers.all = [SavedServer(address: "http://rex:wrong@mac-mini:7778", name: "Mini"), SavedServer(address: "http://other:7777")]
        let screen = PresenterTester { [rex, servers] in ServersPresenter(rex: rex, servers: servers) }
        screen.send(.editClicked(servers.all[0]))
        let edited = try await screen.state { $0.editing != nil }
        XCTAssertEqual([edited.address, edited.user, edited.password], ["http://mac-mini:7778", "rex", "wrong"])
        screen.send(.passwordChanged("right"))
        screen.send(.connectClicked)
        try await screen.state { $0.address.isEmpty && $0.editing == nil }
        XCTAssertEqual(servers.all, [SavedServer(address: "http://other:7777"), SavedServer(address: "http://rex:right@mac-mini:7778", name: "Mini")])
        XCTAssertEqual(servers.current, "http://rex:right@mac-mini:7778")
    }

    func testServers_theSignInOfItsOwnFields_goesIntoTheAddress_writtenAsAnAddressNeedsIt() async throws {
        let screen = PresenterTester { [rex, servers] in ServersPresenter(rex: rex, servers: servers) }
        screen.send(.addressChanged("192.168.0.9:7778"))
        screen.send(.passwordChanged("p@ss/word"))
        screen.send(.connectClicked)
        try await screen.state { $0.problem == "A password needs its user name." }
        screen.send(.userChanged("rex"))
        screen.send(.connectClicked)
        try await screen.state { $0.address.isEmpty && $0.user.isEmpty && $0.password.isEmpty }
        XCTAssertEqual(servers.all, [SavedServer(address: "http://rex:p%40ss%2Fword@192.168.0.9:7778")])
        XCTAssertEqual(RexEndpoint(servers.all[0].address)?.signIn?.password, "p@ss/word")
    }

    func testSessions_showWhatNeedsYou_andOpenIt() async throws {
        rex.snapshot = work
        let screen = PresenterTester { [rex, servers, toaster] in SessionsPresenter(rex: rex, servers: servers, toaster: toaster) }
        XCTAssertEqual(screen.current.needingYou, [agent])
        XCTAssertEqual(screen.current.sessions.first?.label, "work")
        screen.send(.needsYouClicked)
        screen.send(.newClicked(sessionId: "s1"))
        XCTAssertEqual(screen.navigator.calls, [.push(AnyNavKey(Pane(terminalId: "b1"))), .push(AnyNavKey(NewTerminal(sessionId: "s1")))])
        rex.snapshot = work.updating(terminal: "b1") { $0.status = ProgramStatus(state: .working) }
        try await screen.state { $0.needingYou.isEmpty }
    }

    func testPane_readsTheScreen_findsTheQuestion_andAnswersWithItsDigit() async throws {
        rex.snapshot = work
        rex.link = .connected("x")
        rex.screens["b1"] = "Do you want to proceed?\n❯ 1. Yes\n  2. No"
        let screen = PresenterTester { [rex, toaster] in PanePresenter(key: Pane(terminalId: "b1"), rex: rex, toaster: toaster, copier: Copier(), sender: TerminalSender(rex: rex, toaster: toaster)) }
        let asked = try await screen.state { $0.prompt != nil }
        XCTAssertEqual(asked.terminal, agent)
        screen.send(.optionClicked(try XCTUnwrap(asked.prompt?.options.last)))
        try await screen.state { $0.isSending }
        try await screen.state { !$0.isSending }
        XCTAssertEqual(rex.pressed, ["2"])
    }

    func testPane_leavesWhenItsTerminalIsClosed_andNotBeforeItWasSeen() async throws {
        rex.link = .connected("x")
        let screen = PresenterTester { [rex, toaster] in PanePresenter(key: Pane(terminalId: "b1"), rex: rex, toaster: toaster, copier: Copier(), sender: TerminalSender(rex: rex, toaster: toaster)) }
        try await screen.settle()
        XCTAssertEqual(screen.navigator.calls, [])
        rex.snapshot = work
        try await screen.state { $0.terminal != nil }
        try await screen.settle()
        rex.snapshot = RexSnapshot()
        try await screen.state { $0.terminal == nil }
        try await screen.settle()
        XCTAssertEqual(screen.navigator.calls, [.back])
    }

    func testPane_aReplyIsSentOnce_andTheDraftIsEmptied() async throws {
        rex.snapshot = work
        rex.link = .connected("x")
        let screen = PresenterTester { [rex, toaster] in PanePresenter(key: Pane(terminalId: "b2"), rex: rex, toaster: toaster, copier: Copier(), sender: TerminalSender(rex: rex, toaster: toaster)) }
        screen.send(.draftChanged("ls -la"))
        screen.send(.sendClicked)
        try await screen.state { $0.draft.isEmpty && !$0.isSending }
        try await screen.settle()
        XCTAssertEqual(rex.sent, ["ls -la"])
        screen.send(.keyClicked(TerminalKey("c")))
        try await screen.settle()
        XCTAssertEqual(rex.pressed, ["^C"])
    }

    func testPane_aReplyThatFails_staysInTheField() async throws {
        rex.snapshot = work
        rex.link = .connected("x")
        rex.failure = RexFailure(code: "not_found", message: "block not found", status: 404)
        let screen = PresenterTester { [rex, toaster] in PanePresenter(key: Pane(terminalId: "b2"), rex: rex, toaster: toaster, copier: Copier(), sender: TerminalSender(rex: rex, toaster: toaster)) }
        screen.send(.draftChanged("hello"))
        screen.send(.sendClicked)
        try await screen.state { $0.isSending }
        let after = try await screen.state { !$0.isSending }
        XCTAssertEqual(after.draft, "hello")
        XCTAssertEqual(rex.sent, [])
    }

    func testSessions_asksBeforeClosingASession() async throws {
        rex.snapshot = work
        let screen = PresenterTester { [rex, servers, toaster] in SessionsPresenter(rex: rex, servers: servers, toaster: toaster) }
        let session = try XCTUnwrap(work.sessions.first)
        screen.send(.closeSessionClicked(session))
        try await screen.state { $0.closing == session }
        screen.send(.closeSessionDismissed)
        try await screen.state { $0.closing == nil }
        try await screen.settle()
        XCTAssertEqual(rex.closed, [])
        screen.send(.closeSessionClicked(session))
        try await screen.state { $0.closing != nil }
        screen.send(.closeSessionConfirmed)
        try await screen.state { $0.closing == nil }
        try await screen.settle()
        XCTAssertEqual(rex.closed, ["s1"])
    }

    func testSessions_asksBeforeClosingATerminal() async throws {
        rex.snapshot = work
        let screen = PresenterTester { [rex, servers, toaster] in SessionsPresenter(rex: rex, servers: servers, toaster: toaster) }
        let terminal = try XCTUnwrap(work.terminal("b2"))
        screen.send(.closeTerminalClicked(terminal))
        try await screen.state { $0.closingTerminal == terminal }
        screen.send(.closeTerminalDismissed)
        try await screen.state { $0.closingTerminal == nil }
        try await screen.settle()
        XCTAssertEqual(rex.closed, [])
        screen.send(.closeTerminalClicked(terminal))
        try await screen.state { $0.closingTerminal != nil }
        screen.send(.closeTerminalConfirmed)
        try await screen.state { $0.closingTerminal == nil }
        try await screen.settle()
        XCTAssertEqual(rex.closed, ["b2"])
    }

    func testPane_asksBeforeClosingItsTerminal() async throws {
        rex.snapshot = work
        rex.link = .connected("x")
        let screen = PresenterTester { [rex, toaster] in PanePresenter(key: Pane(terminalId: "b2"), rex: rex, toaster: toaster, copier: Copier(), sender: TerminalSender(rex: rex, toaster: toaster)) }
        screen.send(.closeClicked)
        try await screen.state { $0.closingTerminal?.id == "b2" }
        screen.send(.closeDismissed)
        try await screen.state { $0.closingTerminal == nil }
        try await screen.settle()
        XCTAssertEqual(rex.closed, [])
        screen.send(.closeClicked)
        try await screen.state { $0.closingTerminal != nil }
        screen.send(.closeConfirmed)
        try await screen.state { $0.closingTerminal == nil }
        try await screen.settle()
        XCTAssertEqual(rex.closed, ["b2"])
    }

    func testSessions_nameTheServer() async throws {
        servers.current = "http://mac-mini:7777"
        let unsaved = PresenterTester { [rex, servers, toaster] in SessionsPresenter(rex: rex, servers: servers, toaster: toaster) }
        XCTAssertEqual(unsaved.current.serverName, "http://mac-mini:7777")
        unsaved.stop()
        servers.save(SavedServer(address: "http://mac-mini:7777", name: "Mac mini"))
        let saved = PresenterTester { [rex, servers, toaster] in SessionsPresenter(rex: rex, servers: servers, toaster: toaster) }
        XCTAssertEqual(saved.current.serverName, "Mac mini")
        servers.current = nil
        let none = PresenterTester { [rex, servers, toaster] in SessionsPresenter(rex: rex, servers: servers, toaster: toaster) }
        XCTAssertEqual(none.current.serverName, "")
    }

    func testPane_traysWrapAndSession() async throws {
        rex.snapshot = work
        rex.link = .connected("x")
        rex.screens["b2"] = "$ ls\nREADME.md"
        let screen = PresenterTester { [rex, toaster] in PanePresenter(key: Pane(terminalId: "b2"), rex: rex, toaster: toaster, copier: Copier(), sender: TerminalSender(rex: rex, toaster: toaster)) }
        let first = try await screen.state { !$0.screen.isEmpty }
        XCTAssertEqual(first.screen, TerminalScreen(plain: "$ ls\nREADME.md"))
        XCTAssertEqual(first.sessionLabel, "work")
        XCTAssertTrue(first.wraps)
        XCTAssertEqual(first.tray, PaneTray.none)
        XCTAssertEqual(first.quickGroups.map(\.title), ["Confirm", "Common"])
        screen.send(.wrapToggled)
        try await screen.state { !$0.wraps }
        screen.send(.trayClicked(.keys))
        try await screen.state { $0.tray == .keys }
        screen.send(.trayClicked(.quick))
        try await screen.state { $0.tray == .quick }
        screen.send(.trayClicked(.quick))
        try await screen.state { $0.tray == PaneTray.none }
        screen.send(.trayClicked(.quick))
        try await screen.state { $0.tray == .quick }
        screen.send(.quickReplyClicked("continue"))
        try await screen.state { $0.tray == PaneTray.none && !$0.isSending }
        try await screen.settle()
        XCTAssertEqual(rex.sent, ["continue"])
    }

    func testNewTerminal_startsTheProgram_andOpensItsTerminal() async throws {
        let screen = PresenterTester { [rex] in NewTerminalPresenter(key: NewTerminal(sessionId: "s1"), rex: rex) }
        screen.send(.commandChanged("claude"))
        screen.send(.directoryChanged("~/code"))
        screen.send(.startClicked)
        try await screen.state { $0.isStarting }
        try await screen.state { !$0.isStarting }
        XCTAssertEqual(rex.started, [TerminalProgram(command: "claude", directory: "~/code")])
        XCTAssertEqual(screen.navigator.calls, [.back, .push(AnyNavKey(Pane(terminalId: "new-in-s1")))])
    }
}
