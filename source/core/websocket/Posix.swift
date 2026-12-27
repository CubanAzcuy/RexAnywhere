// Every call into the C library is in this file, so the rest of the module is the same Swift everywhere.
#if canImport(Darwin)
import Darwin
#elseif canImport(Glibc)
import Glibc
#elseif canImport(Musl)
import Musl
#elseif canImport(Android)
import Android
#endif

/// A connected stream socket, by its file descriptor.
enum Posix {
    #if canImport(Glibc)
    private static let stream = Int32(SOCK_STREAM.rawValue)
    #else
    private static let stream = SOCK_STREAM
    #endif
    #if canImport(Darwin)
    private static let sendFlags: Int32 = 0             // SO_NOSIGPIPE on the socket instead
    #else
    private static let sendFlags = Int32(MSG_NOSIGNAL)
    #endif

    static func connect(host: String, port: Int, timeoutMs: Int32) throws -> Int32 {
        var hints = addrinfo()
        hints.ai_family = AF_UNSPEC
        hints.ai_socktype = stream
        var list: UnsafeMutablePointer<addrinfo>?
        let found = getaddrinfo(host, String(port), &hints, &list)
        guard found == 0, let first = list else { throw WebSocketError.cannotConnect("\(host) was not found") }
        defer { freeaddrinfo(list) }
        var reason = "no address"
        var next: UnsafeMutablePointer<addrinfo>? = first
        while let info = next {
            next = info.pointee.ai_next
            let fd = socket(info.pointee.ai_family, info.pointee.ai_socktype, info.pointee.ai_protocol)
            guard fd >= 0 else { continue }
            guard let address = UnsafePointer<sockaddr>(info.pointee.ai_addr) else {
                _ = close(fd)
                continue
            }
            if let failure = connect(fd, address, info.pointee.ai_addrlen, timeoutMs) {
                reason = failure
                _ = close(fd)
                continue
            }
            var on: Int32 = 1
            _ = setsockopt(fd, Int32(IPPROTO_TCP), TCP_NODELAY, &on, socklen_t(MemoryLayout<Int32>.size))
            prepare(fd)
            return fd
        }
        throw WebSocketError.cannotConnect("\(host):\(port): \(reason)")
    }

    static func connect(unixSocket path: String, timeoutMs: Int32) throws -> Int32 {
        var address = sockaddr_un()
        let offset = MemoryLayout<sockaddr_un>.offset(of: \sockaddr_un.sun_path) ?? 2, bytes = Array(path.utf8)
        guard bytes.count < MemoryLayout<sockaddr_un>.size - offset else { throw WebSocketError.cannotConnect("the socket's path is too long: \(path)") }
        address.sun_family = sa_family_t(AF_UNIX)
        withUnsafeMutableBytes(of: &address) { raw in
            for (index, byte) in bytes.enumerated() { raw[offset + index] = byte }
        }
        let fd = socket(AF_UNIX, stream, 0)
        guard fd >= 0 else { throw WebSocketError.cannotConnect(lastError()) }
        let failure = withUnsafePointer(to: &address) {
            $0.withMemoryRebound(to: sockaddr.self, capacity: 1) { connect(fd, $0, socklen_t(MemoryLayout<sockaddr_un>.size), timeoutMs) }
        }
        if let failure {
            _ = close(fd)
            throw WebSocketError.cannotConnect("\(path): \(failure)")
        }
        prepare(fd)
        return fd
    }

    /// Nil when connected, else why not. It waits no longer than `timeoutMs`, where the system's own wait is over a minute.
    private static func connect(_ fd: Int32, _ address: UnsafePointer<sockaddr>, _ length: socklen_t, _ timeoutMs: Int32) -> String? {
        let flags = fcntl(fd, F_GETFL, 0)
        _ = fcntl(fd, F_SETFL, flags | O_NONBLOCK)
        defer { _ = fcntl(fd, F_SETFL, flags) }
        #if canImport(Darwin)
        let result = Darwin.connect(fd, address, length)
        #elseif canImport(Glibc)
        let result = Glibc.connect(fd, address, length)
        #elseif canImport(Musl)
        let result = Musl.connect(fd, address, length)
        #else
        let result = Android.connect(fd, address, length)
        #endif
        if result == 0 { return nil }
        guard errno == EINPROGRESS else { return lastError() }
        var waiting = pollfd(fd: fd, events: Int16(POLLOUT), revents: 0)
        guard poll(&waiting, 1, timeoutMs) > 0 else { return "no answer" }
        var failure: Int32 = 0, size = socklen_t(MemoryLayout<Int32>.size)
        _ = getsockopt(fd, SOL_SOCKET, SO_ERROR, &failure, &size)
        return failure == 0 ? nil : String(cString: strerror(failure))
    }

    private static func prepare(_ fd: Int32) {
        #if canImport(Darwin)
        var on: Int32 = 1
        _ = setsockopt(fd, SOL_SOCKET, SO_NOSIGPIPE, &on, socklen_t(MemoryLayout<Int32>.size))        // a closed connection is an error, not the end of the app
        #endif
    }

    /// What has arrived, at most `maximum` bytes; it waits for the first of them. Empty when the other side closed. Nil when `timeoutMs` passed
    /// with nothing (a negative one waits forever).
    static func receive(_ fd: Int32, maximum: Int = 65536, timeoutMs: Int32 = -1) throws -> [UInt8]? {
        if timeoutMs >= 0 {
            var waiting = pollfd(fd: fd, events: Int16(POLLIN), revents: 0)
            if poll(&waiting, 1, timeoutMs) == 0 { return nil }
        }
        var bytes = [UInt8](repeating: 0, count: maximum)
        while true {
            let count = bytes.withUnsafeMutableBytes { recv(fd, $0.baseAddress, maximum, 0) }
            if count >= 0 {
                bytes.removeSubrange(count...)
                return bytes
            }
            if errno != EINTR { throw WebSocketClosed(code: 1006, reason: lastError()) }
        }
    }

    static func send(_ fd: Int32, _ bytes: [UInt8]) throws {
        var sent = 0
        while sent < bytes.count {
            let count = bytes.withUnsafeBytes { Self.sendSome(fd, $0.baseAddress! + sent, bytes.count - sent) }
            if count > 0 { sent += count } else if errno != EINTR { throw WebSocketClosed(code: 1006, reason: lastError()) }
        }
    }

    private static func sendSome(_ fd: Int32, _ bytes: UnsafeRawPointer, _ count: Int) -> Int {
        #if canImport(Darwin)
        Darwin.send(fd, bytes, count, sendFlags)
        #elseif canImport(Glibc)
        Glibc.send(fd, bytes, count, sendFlags)
        #elseif canImport(Musl)
        Musl.send(fd, bytes, count, sendFlags)
        #else
        Android.send(fd, bytes, count, sendFlags)
        #endif
    }

    /// Ends both directions, which also wakes a thread that waits in `receive`. The descriptor stays until `release`.
    static func hangUp(_ fd: Int32) { _ = shutdown(fd, Int32(SHUT_RDWR)) }

    static func release(_ fd: Int32) { _ = close(fd) }

    private static func lastError() -> String { String(cString: strerror(errno)) }
}
