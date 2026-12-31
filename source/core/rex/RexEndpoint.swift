import CoreWebSocket

/// Where a Rex server is, as a person types it: `https://rex.my-tailnet.ts.net`, `http://100.64.0.7:7777`, `mac-mini:7777`, or
/// `unix:///run/user/1000/rex/server.sock` for one on this computer. Behind a reverse proxy it may have a path (`https://host/rex`) and a
/// user name with password (`https://name:password@host`), where `/ ? # %` in either is written as `%2F %3F %23 %25`.
public struct RexEndpoint: Hashable, Sendable {
    public let transport: WebSocketAddress.Transport
    /// What comes before every path of Rex's, such as `/rex`; empty, or it starts with a slash and doesn't end with one.
    public let prefix: String
    /// The sign-in for a proxy: both, or neither.
    private var user: String?, password: String?

    public var hasPassword: Bool { password != nil }

    /// The sign-in for a proxy as it was typed, not as an address writes it.
    public var signIn: (user: String, password: String)? {
        if let user, let password { (user, password) } else { nil }
    }

    /// The same server with this sign-in; an empty user name takes it away. A socket of this computer has none.
    public func signingIn(user: String, password: String) -> RexEndpoint {
        guard case .network = transport else { return self }
        var endpoint = self
        endpoint.user = user.isEmpty ? nil : user
        endpoint.password = user.isEmpty ? nil : password
        return endpoint
    }

    public init(_ transport: WebSocketAddress.Transport) {
        self.transport = transport
        prefix = ""
        user = nil
        password = nil
    }

    /// Nil when `text` is no address. Without `http://` or `https://`, an address with a port is plain and one without is secure.
    public init?(_ text: String) {
        var rest = Substring(text.filter { !$0.isWhitespace })
        guard !rest.isEmpty else { return nil }
        if rest.hasPrefix("unix://") || rest.hasPrefix("/") {
            let path = Self.percentDecoded(rest.hasPrefix("/") ? rest : rest.dropFirst(7))
            guard path.hasPrefix("/"), path.count > 1 else { return nil }
            transport = .unixSocket(path: path)
            prefix = ""
            user = nil
            password = nil
            return
        }
        var isSecure: Bool?
        for (scheme, secure) in [("https://", true), ("wss://", true), ("http://", false), ("ws://", false)] where rest.lowercased().hasPrefix(scheme) {
            isSecure = secure
            rest = rest.dropFirst(scheme.count)
        }
        guard !rest.contains("://") else { return nil }
        let authority = rest.prefix { $0 != "/" && $0 != "?" && $0 != "#" }
        let tail = rest[authority.endIndex...]
        // Most likely a password with `/ ? #` typed as it is: refused, so that no part of it is taken for a path and shown.
        guard !tail.contains("@") else { return nil }
        rest = authority
        var user: String?, password: String?
        if let at = rest.lastIndex(of: "@") {
            // A name alone is an account's, which only a login server reads: it is left out.
            let account = rest[..<at]
            if let colon = account.firstIndex(of: ":") {
                user = Self.percentDecoded(account[..<colon])
                password = Self.percentDecoded(account[account.index(after: colon)...])
            }
            rest = rest[rest.index(after: at)...]
        }
        var path = tail.prefix { $0 != "?" && $0 != "#" }
        while path.hasSuffix("/") { path = path.dropLast() }
        prefix = Self.percentEncoded(path, keeping: "/:%")
        self.user = user
        self.password = password
        var host = rest, port: Int?
        if rest.hasPrefix("[") {                                                                // an IPv6 address
            guard let end = rest.firstIndex(of: "]") else { return nil }
            host = rest[rest.index(after: rest.startIndex)..<end]
            let after = rest[rest.index(after: end)...]
            if after.hasPrefix(":") { port = Int(after.dropFirst()) } else if !after.isEmpty { return nil }
        } else if let colon = rest.lastIndex(of: ":") {
            host = rest[..<colon]
            port = Int(rest[rest.index(after: colon)...])
            guard port != nil else { return nil }
        }
        guard !host.isEmpty, !host.hasPrefix("-"), port.map({ (1...65535).contains($0) }) ?? true else { return nil }
        let secure = isSecure ?? (port == nil)
        transport = .network(host: String(host), port: port ?? (secure ? 443 : 80), isSecure: secure)
    }

    /// The address written out in full, the same for every way of typing it. It is what is saved, password and all: what a person is shown
    /// is `SavedServer.shown`.
    public var text: String {
        switch transport {
        case .unixSocket(let path): return "unix://\(path)"
        case .network(let host, let port, let isSecure):
            let name = host.contains(":") ? "[\(host)]" : host
            var account = ""
            if let user, let password { account = "\(Self.percentEncoded(user[...])):\(Self.percentEncoded(password[...]))@" }
            return (isSecure ? "https://" : "http://") + account + name + (port == (isSecure ? 443 : 80) ? "" : ":\(port)") + prefix
        }
    }

    func address(_ path: String) -> WebSocketAddress {
        var authorization: String?
        if let user, let password { authorization = WebSocketAddress.basicAuthorization(user: user, password: password) }
        return WebSocketAddress(transport, path: prefix + path, authorization: authorization)
    }

    /// Every byte that may not stand in an address as it is becomes `%XX`. `keeping`: these stay too.
    private static func percentEncoded(_ text: Substring, keeping: String = "") -> String {
        let plain = Set(("ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789-._~!$&'()*+,;=" + keeping).utf8)
        let digits = Array("0123456789ABCDEF")
        var encoded = ""
        for byte in text.utf8 {
            if plain.contains(byte) { encoded.unicodeScalars.append(Unicode.Scalar(byte)) }
            else { encoded += "%\(digits[Int(byte >> 4)])\(digits[Int(byte & 15)])" }
        }
        return encoded
    }

    private static func percentDecoded(_ text: Substring) -> String {
        var bytes: [UInt8] = [], rest = Array(text.utf8)[...]
        while let byte = rest.first {
            if byte == UInt8(ascii: "%"), rest.count >= 3, let value = UInt8(String(decoding: rest.dropFirst().prefix(2), as: UTF8.self), radix: 16) {
                bytes.append(value)
                rest = rest.dropFirst(3)
            } else {
                bytes.append(byte)
                rest = rest.dropFirst()
            }
        }
        return String(decoding: bytes, as: UTF8.self)
    }
}
