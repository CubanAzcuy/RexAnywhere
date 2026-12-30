import DataRexApi
import DataServersApi
import SafeDI
import SwiftMultiplatformRuntime

/// What the platform does for the alerts: its notifications, and keeping the app alive behind other apps. Main thread only.
public protocol AlertSystem: AnyObject {
    func post(_ alert: TerminalAlert)
    func withdraw(terminalId: String)
    func withdrawAll()
    /// While `status` has a text the connection is kept up also in the background, and the text says how it is. nil ends that.
    func keepConnection(_ status: String?)
    /// `opened` gets the terminal of a tapped notification, `disconnected` is told when the person ends the background connection.
    func listen(opened: @escaping @MainActor (String) -> Void, disconnected: @escaping @MainActor () -> Void)
}

/// Follows the repository, also with no screen shown, and tells the platform what to say about it.
@Instantiable
public final class AlertWatcher: Instantiable {
    @Received private let rex: any RexRepository
    @Received private let servers: any ServersRepository
    @Received private let alertSystem: any AlertSystem

    /// The terminal that a tapped notification asks for, until the app has gone there.
    public let requested = mutableStateOf(String?.none)
    /// nil until the server has been read once.
    private var book: AlertBook?
    private var address: String?
    private var open: String?
    private var keptStatus: String?
    private var isStarted = false

    public init(rex: any RexRepository, servers: any ServersRepository, alertSystem: any AlertSystem) {
        self.rex = rex
        self.servers = servers
        self.alertSystem = alertSystem
    }

    public func start() {
        guard !isStarted else { return }
        isStarted = true
        rex.onChange = { [weak self] in self?.update() }
        servers.onChange = { [weak self] in self?.update() }
        alertSystem.listen(opened: { [weak self] id in self?.requested.value = id }, disconnected: { [weak self] in self?.rex.disconnect() })
        update()
    }

    /// The terminal the person is looking at; nil for none, also while the app is in the background.
    public func showing(_ terminalId: String?) {
        open = terminalId
        update()
    }

    /// For when the platform may now allow what it didn't before: the app came to the front, or a permission was given.
    public func retryConnection() {
        keptStatus = nil
        update()
    }

    private func update() {
        guard isStarted else { return }
        updateAlerts()
        updateConnection()
    }

    private func updateAlerts() {
        let link = rex.link
        if link.address != address || !servers.notifiesWhenWaiting {
            // Another server, none, or no alerts wanted: start again from a first look.
            if book != nil || link.address != address { alertSystem.withdrawAll() }
            address = link.address
            book = nil
        }
        guard servers.notifiesWhenWaiting else { return }
        if let book {
            let (next, changes) = book.noting(rex.snapshot, open: open)
            self.book = next
            for change in changes {
                switch change {
                case .post(let alert): alertSystem.post(alert)
                case .withdraw(let id): alertSystem.withdraw(terminalId: id)
                }
            }
        } else if case .connected = link {
            book = AlertBook(baseline: rex.snapshot)
        }
    }

    private func updateConnection() {
        var status: String?
        // Only once a server has answered: an address that never does needs nothing kept.
        if book != nil, let address {
            let name = servers.all.first { $0.address == address }?.title ?? SavedServer(address: address).shown
            if case .connected = rex.link { status = "Connected to \(name)" } else { status = "Reconnecting to \(name)" }
        }
        guard status != keptStatus else { return }
        keptStatus = status
        alertSystem.keepConnection(status)
    }
}
