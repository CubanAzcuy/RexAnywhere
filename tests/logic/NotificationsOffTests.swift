import DataRexApi
import DataServersApi
import FeatureServersImpl
import XCTest

/// The servers page says when the system does not let the app notify.
@MainActor
final class NotificationsOffTests: XCTestCase {
    func testSaidWhenTheSettingIsOnAndTheSystemSaysNo() async throws {
        let rex = FakeRex(), servers = FakeServers()
        servers.areNotificationsBlocked = true
        let tester = PresenterTester { ServersPresenter(rex: rex, servers: servers) }
        _ = try await tester.state { $0.notificationsOff }
        tester.stop()
    }

    func testNotSaidWhileTheSettingIsOff() async throws {
        let rex = FakeRex(), servers = FakeServers()
        servers.areNotificationsBlocked = true
        servers.notifiesWhenWaiting = false
        let tester = PresenterTester { ServersPresenter(rex: rex, servers: servers) }
        let state = try await tester.state { !$0.notifies }
        XCTAssertFalse(state.notificationsOff)
        tester.stop()
    }
}
