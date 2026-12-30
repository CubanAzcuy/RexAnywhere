import COpenSSL
import Glibc

/// TLS by the system's OpenSSL, checked against the system's certificates and the host's name.
///
/// The socket never waits inside OpenSSL: one `SSL` must not be in two calls at once, so every call to it is made under `lock` and returns at
/// once, and the waiting for the socket is done outside, where the reading thread does not keep the sending one out.
final class OpenSslTransport: ByteTransport, @unchecked Sendable {
    private let fd: Int32
    private let context: OpaquePointer
    private let ssl: OpaquePointer
    private var lock = pthread_mutex_t()

    static func open(host: String, port: Int, timeoutMs: Int32) throws -> OpenSslTransport {
        _ = signal(SIGPIPE, SIG_IGN)        // OpenSSL writes with `write`: a closed connection has to be an error, not the end of the app
        let fd = try Posix.connect(host: host, port: port, timeoutMs: timeoutMs)
        _ = fcntl(fd, F_SETFL, fcntl(fd, F_GETFL, 0) | O_NONBLOCK)
        guard let context = SSL_CTX_new(TLS_client_method()), let ssl = SSL_new(context) else {
            _ = close(fd)
            throw WebSocketError.cannotConnect("OpenSSL could not start")
        }
        let transport = OpenSslTransport(fd, context, ssl)
        do {
            try transport.handshake(host, port, timeoutMs)
        } catch {
            transport.release()
            throw error
        }
        return transport
    }

    private init(_ fd: Int32, _ context: OpaquePointer, _ ssl: OpaquePointer) {
        self.fd = fd
        self.context = context
        self.ssl = ssl
        pthread_mutex_init(&lock, nil)
    }

    private func handshake(_ host: String, _ port: Int, _ timeoutMs: Int32) throws {
        _ = rex_require_tls12(context)
        _ = SSL_CTX_set_default_verify_paths(context)
        SSL_set_verify(ssl, SSL_VERIFY_PEER, nil)
        // An address is compared with the certificate's addresses and is not sent as a server's name.
        var binary = in6_addr()
        if inet_pton(AF_INET, host, &binary) == 1 || inet_pton(AF_INET6, host, &binary) == 1 {
            _ = X509_VERIFY_PARAM_set1_ip_asc(SSL_get0_param(ssl), host)
        } else {
            _ = rex_set_server_name(ssl, host)
            _ = SSL_set1_host(ssl, host)
        }
        _ = SSL_set_fd(ssl, fd)
        while true {
            ERR_clear_error()
            let result = SSL_connect(ssl)
            if result == 1 { return }
            let problem = SSL_get_error(ssl, result)
            let verified = SSL_get_verify_result(ssl)
            if verified != Int(X509_V_OK) { throw WebSocketError.certificate(String(cString: X509_verify_cert_error_string(verified))) }
            guard problem == SSL_ERROR_WANT_READ || problem == SSL_ERROR_WANT_WRITE else {
                throw WebSocketError.cannotConnect("\(host):\(port): \(Self.lastError())")
            }
            guard wait(for: problem, timeoutMs) else { throw WebSocketError.cannotConnect("\(host):\(port): no answer") }
        }
    }

    func send(_ bytes: [UInt8]) throws {
        var sent = 0
        while sent < bytes.count {
            pthread_mutex_lock(&lock)
            ERR_clear_error()
            let result = bytes.withUnsafeBytes { SSL_write(ssl, $0.baseAddress! + sent, Int32(bytes.count - sent)) }
            let problem = result > 0 ? SSL_ERROR_NONE : SSL_get_error(ssl, result)
            pthread_mutex_unlock(&lock)
            if result > 0 { sent += Int(result) }
            else if problem == SSL_ERROR_WANT_READ || problem == SSL_ERROR_WANT_WRITE { _ = wait(for: problem, -1) }
            else { throw WebSocketClosed(code: 1006, reason: Self.lastError()) }
        }
    }

    func receive(timeoutMs: Int32) throws -> [UInt8]? {
        var bytes = [UInt8](repeating: 0, count: 65536)
        while true {
            pthread_mutex_lock(&lock)
            ERR_clear_error()
            let count = bytes.withUnsafeMutableBytes { SSL_read(ssl, $0.baseAddress, 65536) }
            let problem = count > 0 ? SSL_ERROR_NONE : SSL_get_error(ssl, count)
            pthread_mutex_unlock(&lock)
            if count > 0 {
                bytes.removeSubrange(Int(count)...)
                return bytes
            }
            switch problem {
            case SSL_ERROR_ZERO_RETURN: return []
            case SSL_ERROR_WANT_READ, SSL_ERROR_WANT_WRITE: if !wait(for: problem, timeoutMs) { return nil }
            // A server that closes without TLS's goodbye.
            default: return []
            }
        }
    }

    /// Until the socket is ready for what OpenSSL asked; false when the time passed first.
    private func wait(for problem: Int32, _ timeoutMs: Int32) -> Bool {
        var waiting = pollfd(fd: fd, events: Int16(problem == SSL_ERROR_WANT_WRITE ? POLLOUT : POLLIN), revents: 0)
        while true {
            let result = poll(&waiting, 1, timeoutMs)
            if result >= 0 { return result > 0 }
            if errno != EINTR { return true }       // the next call to OpenSSL says what is wrong
        }
    }

    func hangUp() { Posix.hangUp(fd) }

    func release() {
        SSL_free(ssl)
        SSL_CTX_free(context)
        Posix.release(fd)
        pthread_mutex_destroy(&lock)
    }

    private static func lastError() -> String {
        let code = ERR_get_error()
        guard code != 0, let text = ERR_reason_error_string(code) else { return "the secure connection failed" }
        return String(cString: text)
    }
}
