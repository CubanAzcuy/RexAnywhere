import CoreNavigation
import FeatureNewTerminalApi
import FeaturePaneApi
import FeatureServersApi
import FeatureSessionsApi
import SwiftMultiplatformNavigation
import XCTest

/// The app's back stack as two columns use it: a terminal or the form is the one detail, the sessions and servers are the list.
@MainActor
final class NavigatorTests: XCTestCase {
    private let backStack = NavBackStack(initial: [AnyNavKey(Sessions())])

    private func navigator(_ screen: some NavKey) -> BackStackNavigator {
        BackStackNavigator(backStack, screen: AnyNavKey(screen), hasTwoColumns: true) { $0.as(Pane.self) != nil || $0.as(NewTerminal.self) != nil }
    }

    func testAnotherTerminalReplacesTheOpenOne() {
        navigator(Sessions()).push(Pane(terminalId: "a"))
        navigator(Sessions()).push(Pane(terminalId: "b"))
        XCTAssertEqual(backStack.keys, [AnyNavKey(Sessions()), AnyNavKey(Pane(terminalId: "b"))])
    }

    func testBackFromTheTerminalLeavesTheList() {
        navigator(Sessions()).push(Pane(terminalId: "a"))
        navigator(Pane(terminalId: "a")).back()
        XCTAssertEqual(backStack.keys, [AnyNavKey(Sessions())])
    }

    func testANewTerminalTakesTheFormsPlace() {
        let form = NewTerminal(sessionId: "s1")
        navigator(Sessions()).push(Pane(terminalId: "a"))
        navigator(Sessions()).push(form)
        XCTAssertEqual(backStack.keys, [AnyNavKey(Sessions()), AnyNavKey(form)])
        // What the form's presenter does when the terminal has started.
        let ofForm = navigator(form)
        ofForm.back()
        ofForm.push(Pane(terminalId: "new"))
        XCTAssertEqual(backStack.keys, [AnyNavKey(Sessions()), AnyNavKey(Pane(terminalId: "new"))])
    }

    func testServersOpenInTheListBesideTheTerminal_andCloseAgain() {
        navigator(Sessions()).push(Pane(terminalId: "a"))
        navigator(Sessions()).push(Servers())
        XCTAssertEqual(backStack.keys, [AnyNavKey(Sessions()), AnyNavKey(Servers()), AnyNavKey(Pane(terminalId: "a"))])
        navigator(Servers()).back()
        XCTAssertEqual(backStack.keys, [AnyNavKey(Sessions()), AnyNavKey(Pane(terminalId: "a"))])
    }
}
