/// The bytes under a WebSocket: a plain socket here, and on Android Java's `SSLSocket` for `https` addresses.
public protocol ByteTransport: AnyObject, Sendable {
    /// Sends all of `bytes`, in the order of the calls. A failure that shows only later ends `receive`.
    func send(_ bytes: [UInt8]) throws
    /// What has arrived; it waits for the first of it. Empty when the other side closed. Nil when `timeoutMs` passed with nothing
    /// (a negative one waits forever).
    func receive(timeoutMs: Int32) throws -> [UInt8]?
    /// Ends both directions, which also wakes a thread that waits in `receive`.
    func hangUp()
    /// Frees what the transport holds. Nothing is called after it.
    func release()
}

/// Opens a secure connection, checked against the system's certificates. It waits, so it is called on a thread of its own.
public typealias SecureTransportOpener = @Sendable (_ host: String, _ port: Int, _ timeoutMs: Int32) throws -> any ByteTransport

/// A plain stream socket.
final class SocketTransport: ByteTransport {
    private let fd: Int32

    init(_ fd: Int32) { self.fd = fd }

    func send(_ bytes: [UInt8]) throws { try Posix.send(fd, bytes) }
    func receive(timeoutMs: Int32) throws -> [UInt8]? { try Posix.receive(fd, timeoutMs: timeoutMs) }
    func hangUp() { Posix.hangUp(fd) }
    func release() { Posix.release(fd) }
}
